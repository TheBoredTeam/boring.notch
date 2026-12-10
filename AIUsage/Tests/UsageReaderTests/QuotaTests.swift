import Foundation
import Testing
@testable import UsageSnapshot
@testable import UsageReader

struct QuotaTests {
    @Test func testCodexUsesMeteredBucketsAndKeepsSpendCapDistinct() throws {
        let result = Data(#"""
        {
          "rateLimits": { "primary": { "usedPercent": 50 } },
          "rateLimitsByLimitId": {
            "codex": {
              "individualLimit": { "limit": "2500", "used": "206.57", "remainingPercent": 92, "resetsAt": 1787000000 },
              "primary": { "usedPercent": 5, "windowDurationMins": 300, "resetsAt": 1786000000 }
            }
          }
        }
        """#.utf8)
        let quotas = try CodexQuota.decode(result)
        #expect(quotas.count == 2)
        let spend = try #require(quotas.first(where: { $0.unit == .credits })?.remaining)
        #expect(abs(spend - 2293.43) < 0.001)
        let window = try #require(quotas.first(where: { $0.unit == .percent }))
        #expect(window.remaining == 95)
        #expect(window.resetsAt == Date(timeIntervalSince1970: 1786000000))
    }

    @Test func testDevinShowsExhaustedWindowsWithoutInventingMissingQuota() throws {
        var response = Notch_Devin_StatusResponse()
        response.planInfo.hideDailyQuota = true
        response.userStatus.planStatus.dailyRemainingPercent = 50
        response.userStatus.planStatus.weeklyResetAtUnix = 1786000000
        response.userStatus.planStatus.availableFlowCredits = 2
        #expect(!response.userStatus.planStatus.hasWeeklyRemainingPercent)
        let quotas = try DevinQuota.decode(response.serializedData())
        #expect(quotas.map(\.id) == ["weekly", "flow"])
        #expect(quotas.first?.remaining == 0)
        response.userStatus.planStatus.weeklyResetAtUnix = 0
        #expect(try DevinQuota.decode(response.serializedData()).map(\.id) == ["flow"])
        response.planInfo.billingStrategy = .quota
        #expect(try DevinQuota.decode(response.serializedData()).first?.remaining == 0)
        #expect(throws: UsageReading.Issue.unsupported) { try DevinQuota.decode(Notch_Devin_StatusResponse().serializedData()) }
    }

    @Test func testDevinShowsExhaustedCreditBucketsWithoutInventingAnAllowance() throws {
        var response = Notch_Devin_StatusResponse()
        response.planInfo.monthlyPromptCredits = 100
        response.userStatus.planStatus.usedFlexCredits = 4

        let quotas = try DevinQuota.decode(response.serializedData())
        #expect(quotas.map(\.id) == ["prompt", "flex"])
        #expect(quotas.map(\.remaining) == [0, 0])
        #expect(quotas.first?.limit == 100)
        #expect(quotas.last?.limit == nil)

        response.userStatus.planStatus.availablePromptCredits = -1
        #expect(try DevinQuota.decode(response.serializedData()).map(\.id) == ["flex"])
    }

    @Test func testDevinShowsZeroFlexCreditsWhenOnlyTheMonthlyGrantIsPresent() throws {
        let response = Data([
            0x0a, 0x02, 0x6a, 0x00, // UserStatus with an empty PlanStatus.
            0x12, 0x02, 0x70, 0x64, // PlanInfo field 14: 100 monthly Flex credits.
        ])

        let quotas = try DevinQuota.decode(response)
        #expect(quotas == [UsageLimit(id: "flex", title: "Flex credits", unit: .credits, remaining: 0, limit: 100)])
    }

    @Test func testCopilotPreservesUnlimitedAndNegativeReadingsAreNotQuota() throws {
        let result = Data(#"""
        {"quotas":{"premium_interactions":{"remainingPercentage":77.051,"entitlementRequests":100000,"resetDate":"2026-12-31"},"chat":{"entitlementRequests":-1},"completions":{"remainingPercentage":-4}}}
        """#.utf8)
        let quotas = try CopilotQuota.decode(result)
        #expect(quotas.map(\.id) == ["premium_interactions", "chat"])
        #expect(quotas.first?.remaining == 77.051)
        #expect(quotas.last?.unit == .unlimited)
    }

    @Test func testCredentialParserOnlyAcceptsTheCLIField() throws {
        let config = Data(#"windsurf_api_key = "devin-session-token$sample""#.utf8)
        #expect(try DevinQuota.credential(in: config) == "devin-session-token$sample")
        #expect(throws: UsageReading.Issue.rejected) {
            try DevinQuota.credential(in: Data(#"api_key = "not-the-cli-credential""#.utf8))
        }
    }

    @Test func testExpiredAndMalformedRequestsCannotScheduleAProbe() {
        let now = Date(timeIntervalSince1970: 1000)
        let connection = UUID()
        let request = UsageRequest(connection: connection, expiresAt: now.addingTimeInterval(15))
        #expect(request.isCurrent(for: connection, now: now))
        #expect(!request.isCurrent(for: UUID(), now: now))
        #expect(!request.isCurrent(for: connection, now: now.addingTimeInterval(15)))
        let malformed = UsageRequest(connection: connection, expiresAt: now.addingTimeInterval(16))
        #expect(!malformed.isCurrent(for: connection, now: now))
    }

    @Test func testRPCReadsShortReplyBeforeTheNextRequest() throws {
        let worker = try ProviderProcess("sh", ["-c", #"""
            read -r first
            printf '%s\n' '{"id":1,"result":{"state":"ready"}}'
            read -r second
            printf '%s\n' '{"id":2,"result":{"state":"finished"}}'
            """#], directory: FileManager.default.temporaryDirectory)
        defer { worker.finish() }
        try worker.send(["method": "initialize", "id": 1])
        #expect(try worker.result(for: 1)["state"] as? String == "ready")
        try worker.send(["method": "read", "id": 2])
        #expect(try worker.result(for: 2)["state"] as? String == "finished")
    }

    @Test func testSnapshotRoundTripRejectsSymlinksAndGroupReadableFiles() throws {
        let manager = FileManager.default
        let dir = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try manager.createDirectory(at: dir, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        defer { try? manager.removeItem(at: dir) }
        let path = dir.appendingPathComponent("snapshot.json")
        let snapshot = UsageSnapshot(connection: UUID())
        let exchange = try UsageExchange(opening: dir)
        try exchange.write(snapshot)
        #expect(try exchange.readSnapshot() == snapshot)
        let backup = dir.appendingPathComponent("original.json")
        try manager.moveItem(at: path, to: backup)
        try manager.createSymbolicLink(at: path, withDestinationURL: backup)
        #expect(throws: (any Error).self) { try exchange.readSnapshot() }
        try manager.removeItem(at: path)
        try manager.moveItem(at: backup, to: path)
        try manager.setAttributes([.posixPermissions: 0o640], ofItemAtPath: path.path)
        #expect(throws: (any Error).self) { try exchange.readSnapshot() }
    }
}

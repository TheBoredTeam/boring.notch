import Foundation
import Testing
@testable import UsageReader
@testable import UsageSnapshot

struct AdditionalQuotaTests {
    @Test func claudeUsesRateLimitsButNotContextAndDoesNotResurrectExpiredWindows() throws {
        let at = Date(timeIntervalSince1970: 2000)
        let status = Data(#"""
        {"context_window":{"remaining_percentage":18},"transcript_path":"private",
         "rate_limits":{"five_hour":{"used_percentage":21.25,"resets_at":2100},
                        "seven_day":{"used_percentage":99,"resets_at":2000},
                        "spend_limit":{"used_usd":25,"limit_usd":100}}}
        """#.utf8)
        let decoded = try ClaudeQuota.decode(status, at: at)
        let reading = try #require(decoded)
        #expect(reading.limits.map(\.id) == ["5h", "spend"])
        #expect(reading.limits.map(\.remaining) == [78.75, 75])
        #expect(reading.limits.first?.resetsAt == Date(timeIntervalSince1970: 2100))
        #expect(try ClaudeQuota.decode(Data(#"{"context_window":{"remaining_percentage":99}}"#.utf8), at: at) == nil)
    }

    @Test func exhaustedGatewayUsesTheFreshPercentageEvenWhenDollarDataIsMissingOrOlder() throws {
        let at = Date(timeIntervalSince1970: 2000)
        let payloads = [
            #"{"rate_limits":{"spend_limit":{"used_percentage":105,"resets_at":2100}}}"#,
            #"{"rate_limits":{"spend_limit":{"used_percentage":105,"resets_at":2100,"used_usd":90,"limit_usd":100}}}"#,
        ]
        for payload in payloads {
            let reading = try ClaudeQuota.decode(Data(payload.utf8), at: at)
            #expect(reading?.limits == [
                UsageLimit(id: "spend", title: "Gateway spend cap", unit: .percent, remaining: 0,
                           resetsAt: Date(timeIntervalSince1970: 2100)),
            ])
        }
    }

    @Test func openRouterReportsKeyCapAndFreeRequestsWithoutInventingAnAccountBalance() throws {
        let data = Data(#"{"data":{"limit":50,"limit_remaining":0,"free_model_daily_requests":{"limit":50,"remaining":12},"label":"Ignored"}}"#.utf8)
        let limits = try OpenRouterQuota.decode(data)
        #expect(limits.map(\.unit) == [.dollars, .requests])
        #expect(limits.map(\.remaining) == [0, 12])
        let inconsistent = Data(#"{"data":{"limit":50,"limit_remaining":51,"free_model_daily_requests":{"limit":50,"remaining":12}}}"#.utf8)
        #expect(try OpenRouterQuota.decode(inconsistent).map(\.unit) == [.requests])
        #expect(throws: UsageReading.Issue.unsupported) {
            try OpenRouterQuota.decode(Data(#"{"data":{"limit":null,"limit_remaining":null}}"#.utf8))
        }
    }

    @Test func deepSeekKeepsCurrenciesSeparateAndPreservesAZeroBalance() throws {
        let data = Data(#"{"is_available":true,"balance_infos":[{"currency":"CNY","total_balance":"0.00"},{"currency":"USD","total_balance":"12.25"}]}"#.utf8)
        let limits = try DeepSeekQuota.decode(data)
        #expect(limits.map(\.currencyCode) == ["USD", "CNY"])
        #expect(limits.map(\.remaining) == [12.25, 0])
        #expect(limits.allSatisfy { $0.meter == nil })
    }

    @Test func overviewUsesPercentagesOnlyWhenTheProviderReportsAnApplicableCap() {
        let balance = UsageLimit(id: "balance", title: "Balance", unit: .currency, remaining: 110, currencyCode: "CNY")
        let credits = UsageLimit(id: "credits", title: "Spend cap", unit: .credits, remaining: 500, limit: 2500)
        let dollars = UsageLimit(id: "budget", title: "API key budget", unit: .dollars, remaining: 17.5, limit: 50)
        let percent = UsageLimit(id: "weekly", title: "Weekly quota", unit: .percent, remaining: 0)
        let unlimited = UsageLimit(id: "unlimited", title: "Chat", unit: .unlimited)

        let reading = UsageReading(provider: .devin, limits: [balance, credits])
        #expect(reading.overview.limit == credits)
        #expect(reading.overview.fraction == 0.2)
        #expect(UsageReading(provider: .openRouter, limits: [dollars]).overview.fraction == 0.35)
        #expect(UsageReading(provider: .claude, limits: [percent]).overview.fraction == 0)
        #expect(UsageReading(provider: .deepSeek, limits: [balance]).overview.fraction == nil)
        #expect(UsageReading(provider: .copilot, limits: [unlimited]).overview.fraction == nil)
    }

    @Test func devinOverviewDoesNotPresentExpiredReadingsAsLiveQuota() {
        let checked = Date(timeIntervalSince1970: 1786000000)
        let reset = checked.addingTimeInterval(90)
        let full = UsageLimit(id: "weekly", title: "Weekly quota", unit: .percent, remaining: 100, resetsAt: reset)
        let reading = UsageReading(provider: .devin, checkedAt: checked, limits: [full])
        #expect(reading.liveOverview(at: reset.addingTimeInterval(-1)).fraction == 1)
        #expect(reading.liveOverview(at: reset).fraction == nil)
        #expect(reading.liveOverview(at: reset).stale)

        let fresh = UsageLimit(id: "weekly", title: "Weekly quota", unit: .percent, remaining: 76)
        let updated = UsageReading(provider: .devin, checkedAt: reset, limits: [fresh])
        let staleAt = reset.addingTimeInterval(UsageFiles.staleAfter)
        #expect(updated.liveOverview(at: staleAt.addingTimeInterval(-1)).fraction == 0.76)
        #expect(updated.liveOverview(at: staleAt).fraction == nil)
    }

    @Test func codexOverviewSkipsOnlyTheWindowsThatHaveReset() {
        let checked = Date(timeIntervalSince1970: 1786000000)
        let reset = checked.addingTimeInterval(60)
        let short = UsageLimit(id: "primary", title: "5-hour quota", unit: .percent, remaining: 100, resetsAt: reset)
        let cap = UsageLimit(id: "spend", title: "Spend cap", unit: .credits, remaining: 75, limit: 100,
                             resetsAt: reset.addingTimeInterval(120))
        let reading = UsageReading(provider: .codex, checkedAt: checked, limits: [short, cap])
        #expect(reading.liveOverview(at: reset.addingTimeInterval(-1)).limit == short)
        let active = reading.liveOverview(at: reset)
        #expect(active.limit == cap)
        #expect(active.fraction == 0.75)
        #expect(!active.stale)
        #expect(reading.liveOverview(at: reset.addingTimeInterval(120)).fraction == nil)
    }

    @Test func claudeOverviewRetainsLabeledSessionDataAfterLiveReadingsAgeOut() {
        let checked = Date(timeIntervalSince1970: 1786000000)
        let limit = UsageLimit(id: "weekly", title: "Weekly quota", unit: .percent, remaining: 42)
        let now = checked.addingTimeInterval(UsageFiles.staleAfter)
        let claude = UsageReading(provider: .claude, checkedAt: checked, limits: [limit]).liveOverview(at: now)
        let devin = UsageReading(provider: .devin, checkedAt: checked, limits: [limit]).liveOverview(at: now)
        #expect(claude.limit == limit)
        #expect(claude.fraction == 0.42)
        #expect(claude.stale)
        #expect(devin.fraction == nil)
    }

    @Test func legacyReaderStillDecodesAReportWithAdditionalProviders() throws {
        struct LegacySnapshot: Decodable {
            struct Reading: Decodable {
                enum Provider: String, Decodable { case devin, codex, copilot }
                let provider: Provider
            }
            let readings: [Reading]
        }
        let source = UsageSnapshot(connection: UUID(), readings: [UsageReading(provider: .codex), UsageReading(provider: .deepSeek)])
        let encoded = try JSONEncoder().encode(source)
        #expect(try JSONDecoder().decode(LegacySnapshot.self, from: encoded).readings.map(\.provider) == [.codex])
        #expect(try JSONDecoder().decode(UsageSnapshot.self, from: encoded).providerReadings.map(\.provider) == [.codex, .deepSeek])
    }

    @Test func claudeStatusLineCannotRestoreQuotaAfterTheCliSignsOut() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        defer { try? FileManager.default.removeItem(at: directory) }
        let exchange = try UsageExchange(opening: directory)
        let sample = UsageReading(provider: .claude, limits: [UsageLimit(id: "5h", title: "5h window", unit: .percent, remaining: 50)])
        try exchange.writeClaudeStatus(sample)
        let connection = UUID()
        try exchange.write(UsageSnapshot(connection: connection, readings: [UsageReading(provider: .claude, issue: .awaitingData)]))
        #expect(try exchange.readSnapshot().providerReadings.first?.limits == sample.limits)
        try exchange.write(UsageSnapshot(connection: connection, readings: [UsageReading(provider: .claude, issue: .awaitingGatewayData)]))
        #expect(try exchange.readSnapshot().providerReadings.first?.limits.isEmpty == true)
        let spend = UsageLimit(id: "spend", title: "Gateway spend cap", unit: .dollars, remaining: 75, limit: 100)
        try exchange.writeClaudeStatus(UsageReading(provider: .claude, limits: sample.limits + [spend]))
        #expect(try exchange.readSnapshot().providerReadings.first?.limits == [spend])
        try exchange.write(UsageSnapshot(connection: connection, readings: [UsageReading(provider: .claude, issue: .signIn)]))
        #expect(try exchange.readSnapshot().providerReadings.first?.issue == .signIn)
        #expect(try exchange.readSnapshot().providerReadings.first?.limits.isEmpty == true)
    }
}

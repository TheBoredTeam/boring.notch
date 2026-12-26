import Foundation
import Testing
@testable import UsageReader
@testable import UsageSnapshot

struct CodexTokenQuotaTests {
    @Test func usageBucketsPreserveZeroWithoutInventingUnreportedDays() throws {
        let data = Data(#"""
        {"dailyUsageBuckets":[
          {"startDate":"2026-12-08","tokens":370},
          {"startDate":"2026-12-06","tokens":214},
          {"startDate":"2026-12-08","tokens":390},
          {"startDate":"2026-12-09","tokens":0},
          {"startDate":"2026-12-10","tokens":-1},
          {"startDate":"2026-12-40","tokens":20},
          {"startDate":"2099-01-01","tokens":20}
        ]}
        """#.utf8)
        let days = try CodexQuota.decodeTokenDays(data, now: Date(timeIntervalSince1970: 1_800_000_000))
        #expect(days.map(\.tokens) == [214, 390, 0])
        #expect(days[1].day.timeIntervalSince(days[0].day) == 172_800)
        #expect(try CodexQuota.decodeTokenDays(Data(#"{"dailyUsageBuckets":null}"#.utf8)).isEmpty)
    }

    @Test func optionalTokenHistoryDoesNotBreakTheExistingQuotaExchange() throws {
        struct OlderSnapshot: Decodable {
            let connection: UUID
            let readings: [UsageReading]
        }
        let connection = UUID()
        let old = Data("""
        {"version":1,"connection":"\(connection)","sequence":1,"readings":[]}
        """.utf8)
        #expect(try JSONDecoder().decode(UsageSnapshot.self, from: old).codexTokenDays == nil)
        let capped = UsageReading(provider: .codex, limits: [.init(id: "spend", title: "Spend cap", unit: .percent, remaining: 25)])
        let recent = CodexTokenDay(day: Date(timeIntervalSince1970: 1_799_971_200), tokens: 900)
        let snapshot = UsageSnapshot(connection: connection, readings: [capped], codexTokenDays: [recent])
        let encoded = try JSONEncoder().encode(snapshot)
        #expect(try JSONDecoder().decode(OlderSnapshot.self, from: encoded).readings == [capped])
        #expect(try JSONDecoder().decode(UsageSnapshot.self, from: encoded).codexTokenDays == [recent])
        let defaultRequest = try JSONEncoder().encode(UsageRequest(connection: connection))
        #expect(try JSONDecoder().decode(UsageRequest.self, from: defaultRequest).includeCodexTokens == nil)
    }
}

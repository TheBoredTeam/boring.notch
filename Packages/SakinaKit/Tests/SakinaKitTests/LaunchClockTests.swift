#if DEBUG
import Foundation
import SakinaKit
import Testing

struct LaunchClockTests {
    private let launch = Date(timeIntervalSince1970: 1_766_600_000)

    private func clock(_ arguments: String..., zone: String = "Africa/Cairo") throws -> LaunchClock? {
        let zone = try #require(TimeZone(identifier: zone))
        return LaunchClock(arguments: ["Sakina"] + arguments, launchedAt: launch, timeZone: zone)
    }

    @Test(arguments: [("Africa/Cairo", "2027-01-14T22:30:00Z"), ("Asia/Riyadh", "2027-01-14T21:30:00Z")])
    func startsAtTheGivenMomentAndRunsOn(zone: String, expected: String) throws {
        let clock = try #require(try clock("--mute-adhan", "--now", "2027-01-15 00:30", zone: zone))
        let start = try Date(expected, strategy: .iso8601)
        #expect(clock.date(at: launch) == start)
        #expect(clock.date(at: launch.addingTimeInterval(90)) == start.addingTimeInterval(90))
    }

    @Test(arguments: [
        "", "now", "2027-01-15", "00:30", "2027-13-01 00:30", "2027-02-30 00:30", "2027-01-15 24:30",
        "2027-01-15 00:60", "2027-01-15 00:30 ", "2027-01-15T00:30", "27-01-15 00:30", "2027-04-30 00:30",
    ])
    func ignoresWhatIsNotAMoment(value: String) throws {
        #expect(try clock("--now", value) == nil)
    }

    @Test func needsTheArgumentAndItsValue() throws {
        #expect(try clock() == nil)
        #expect(try clock("2027-01-15 00:30") == nil)
        #expect(try clock("--now") == nil)
        #expect(try clock("--now", "--mute-adhan") == nil)
    }
}
#endif

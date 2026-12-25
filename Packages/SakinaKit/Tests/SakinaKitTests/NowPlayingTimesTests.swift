import Foundation
import SakinaKit
import Testing

struct NowPlayingTimesTests {
    private func times(_ json: String) throws -> NowPlayingTimes {
        try JSONDecoder().decode(NowPlayingTimes.self, from: Data(json.utf8))
    }

    @Test func readsMicroseconds() throws {
        let times = try times(#"""
        {"title": "A", "durationMicros": 200250000, "elapsedTimeMicros": 61123456, "timestampEpochMicros": 1800000000123456}
        """#)

        #expect(times.duration == 200.25)
        #expect(times.elapsedTime == 61.123456)
        #expect(abs(try #require(times.timestamp).timeIntervalSince1970 - 1_800_000_000.123456) < 0.00001)
    }

    @Test func readsTheOldFieldsWithoutMicroseconds() throws {
        let times = try times(#"{"duration": 200.5, "elapsedTime": 12.25, "timestamp": "2027-01-15T08:00:00Z"}"#)

        #expect(times.duration == 200.5)
        #expect(times.elapsedTime == 12.25)
        #expect(times.timestamp == Date(timeIntervalSince1970: 1_800_000_000))
    }

    @Test func prefersMicroseconds() throws {
        let times = try times(#"""
        {"duration": 1, "durationMicros": 2500000, "elapsedTime": 1, "elapsedTimeMicros": 1500000,
         "timestamp": "2027-01-15T08:00:00Z", "timestampEpochMicros": 1800000000500000}
        """#)

        #expect(times.duration == 2.5)
        #expect(times.elapsedTime == 1.5)
        #expect(times.timestamp == Date(timeIntervalSince1970: 1_800_000_000.5))
    }

    @Test(arguments: ["{}", #"{"durationMicros": null, "elapsedTime": null, "timestamp": "yesterday"}"#])
    func leavesOutWhatIsNotThere(json: String) throws {
        let times = try times(json)

        #expect(times.duration == nil)
        #expect(times.elapsedTime == nil)
        #expect(times.timestamp == nil)
    }
}

import Foundation
import SakinaKit
import Testing

struct NowPlayingClockTests {
    private struct Payload: Decodable {
        let playing: Bool?
        let playbackRate: Double?
    }

    private func moment(_ seconds: TimeInterval) -> Date {
        Date(timeIntervalSince1970: 1_800_000_000 + seconds)
    }

    private func report(
        _ json: String, to clock: inout NowPlayingClock, at seconds: TimeInterval, isPartial: Bool = true
    ) throws {
        let data = Data(json.utf8)
        let payload = try JSONDecoder().decode(Payload.self, from: data)
        clock.update(
            try JSONDecoder().decode(NowPlayingTimes.self, from: data), isPlaying: payload.playing,
            rate: payload.playbackRate, isPartial: isPartial, now: moment(seconds)
        )
    }

    private func playing(from place: Int = 10) throws -> NowPlayingClock {
        var clock = NowPlayingClock()
        try report(
            #"{"playing": true, "playbackRate": 1, "elapsedTimeMicros": \#(place * 1_000_000), "timestampEpochMicros": 1800000000000000}"#,
            to: &clock, at: 0.3, isPartial: false
        )
        return clock
    }

    @Test func aFullReportSetsEverything() throws {
        var clock = try playing()
        #expect(clock.position(at: moment(5)) == 15)

        try report("{}", to: &clock, at: 20, isPartial: false)
        #expect(clock.place == 0)
        #expect(clock.date == moment(20))
        #expect(clock.rate == 1)
        #expect(!clock.isPlaying)
    }

    @Test func aPauseAloneStopsThePlace() throws {
        var clock = try playing()
        try report(#"{"playing": false}"#, to: &clock, at: 20)

        #expect(clock.place == 30)
        #expect(clock.date == moment(20))
        #expect(clock.position(at: moment(60)) == 30)
    }

    @Test func aResumeAloneGoesOnFromThePause() throws {
        var clock = try playing()
        try report(#"{"playing": false}"#, to: &clock, at: 20)
        try report(#"{"playing": true}"#, to: &clock, at: 60)

        #expect(clock.position(at: moment(60)) == 30)
        #expect(clock.position(at: moment(70)) == 40)
    }

    @Test func aRepeatedPauseChangesNothing() throws {
        var clock = try playing()
        try report(#"{"playing": false}"#, to: &clock, at: 20)
        let paused = clock
        try report(#"{"playing": false}"#, to: &clock, at: 40)

        #expect(clock == paused)
    }

    @Test func aRepeatedPlayChangesNothing() throws {
        var clock = try playing()
        let before = clock
        try report(#"{"playing": true}"#, to: &clock, at: 20)

        #expect(clock == before)
    }

    @Test func aPauseBeforeAnyReportStaysAtTheStart() throws {
        var clock = NowPlayingClock()
        try report(#"{"playing": false}"#, to: &clock, at: 20)

        #expect(clock == NowPlayingClock())
    }

    @Test func aRateAloneCountsFromItsOwnMoment() throws {
        var clock = try playing()
        try report(#"{"playbackRate": 2}"#, to: &clock, at: 20)

        #expect(clock.position(at: moment(20)) == 30)
        #expect(clock.position(at: moment(30)) == 50)
    }

    @Test func aPauseWithRateZeroKeepsTheTimePlayed() throws {
        var clock = try playing()
        try report(#"{"playing": false, "playbackRate": 0}"#, to: &clock, at: 20)
        try report(#"{"playing": true, "playbackRate": 1}"#, to: &clock, at: 60)

        #expect(clock.position(at: moment(70)) == 40)
    }

    @Test func aPlaceWithItsTimestampWins() throws {
        var clock = try playing()
        try report(
            #"{"playing": false, "elapsedTimeMicros": 29500000, "timestampEpochMicros": 1800000019500000}"#,
            to: &clock, at: 20
        )

        #expect(clock.place == 29.5)
        #expect(clock.date == moment(19.5))
    }

    @Test func aPlaceAloneCountsFromNow() throws {
        var clock = try playing()
        try report(#"{"elapsedTimeMicros": 50000000}"#, to: &clock, at: 20)

        #expect(clock.position(at: moment(20)) == 50)
        #expect(clock.position(at: moment(25)) == 55)
    }

    @Test func aTimestampAloneMeansTheReportedPlaceAgain() throws {
        var clock = try playing(from: 0)
        try report(#"{"timestampEpochMicros": 1800000100000000}"#, to: &clock, at: 100.2)

        #expect(clock.position(at: moment(101)) == 1)
    }

    @Test func aPauseWithATimestampIsAtTheReportedPlace() throws {
        var clock = try playing(from: 0)
        try report(#"{"playing": false, "timestampEpochMicros": 1800000100000000}"#, to: &clock, at: 100.2)

        #expect(clock.place == 0)
        #expect(clock.date == moment(100))
    }

    @Test func aTimestampAfterAPauseAloneMeansTheReportedPlace() throws {
        var clock = try playing(from: 0)
        try report(#"{"playing": false}"#, to: &clock, at: 100)
        try report(#"{"playing": true, "timestampEpochMicros": 1800000120000000}"#, to: &clock, at: 120.2)

        #expect(clock.position(at: moment(121)) == 1)
    }

    @Test func aReportWithoutTimesChangesNothing() throws {
        var clock = try playing()
        let before = clock
        try report(#"{"title": "A", "durationMicros": 5000000}"#, to: &clock, at: 20)

        #expect(clock == before)
    }
}

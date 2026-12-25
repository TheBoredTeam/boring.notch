import Foundation
import SakinaKit
import Testing

struct PlaybackClockTests {
    private let start = Date(timeIntervalSinceReferenceDate: 0)

    private func clock(at place: TimeInterval, rate: Double = 1) -> PlaybackClock {
        PlaybackClock(place: place, rate: rate, at: start)
    }

    @Test func runsAtItsRate() {
        #expect(clock(at: 10).place(at: start + 3) == 13)
        #expect(clock(at: 10, rate: 2).place(at: start + 3) == 16)
        #expect(clock(at: 10, rate: 0).place(at: start + 3) == 10)
        #expect(clock(at: 10).place(at: start - 3) == 10)
    }

    @Test func smallStepsBackAreIgnored() {
        var clock = clock(at: 10)
        clock.report(place: 10.7, rate: 1, at: start + 1)

        #expect(clock.place(at: start + 1) == 11)
        #expect(clock.place(at: start + 2) == 12)
        #expect(clock.corrections == 0)
    }

    @Test func neverStepsBackWhileReportsAreALittleOff() {
        var clock = clock(at: 10)
        for (second, error) in [0.2, -0.2, 0.1, -0.25, 0, -0.1, 0.2, -0.25].enumerated() {
            let now = start + Double(second + 1)
            let before = clock.place(at: now)
            clock.report(place: 11 + Double(second) + error, rate: 1, at: now)
            #expect(clock.place(at: now) >= before)
            #expect(abs(clock.place(at: now) - (11 + Double(second))) <= 0.5)
        }
    }

    @Test(arguments: [60.0, 2, 11.3, 10.4])
    func followsAnythingLarger(place: TimeInterval) {
        var clock = clock(at: 10)
        clock.report(place: place, rate: 1, at: start + 1)

        #expect(clock.place(at: start + 1) == place)
        #expect(clock.corrections == 1)
    }

    @Test func pausingKeepsThePlace() {
        var clock = clock(at: 10)
        clock.report(place: 10.8, rate: 0, at: start + 1)
        #expect(clock.place(at: start + 60) == 11)

        clock.report(place: 10.8, rate: 1, at: start + 60)
        #expect(clock.place(at: start + 61) == 12)
        #expect(clock.corrections == 0)
    }

    @Test func aSeekWhilePausedIsFollowed() {
        var clock = clock(at: 10, rate: 0)
        clock.report(place: 4, rate: 0, at: start + 5)

        #expect(clock.place(at: start + 9) == 4)
        #expect(clock.corrections == 1)
    }
}

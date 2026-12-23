import Foundation
import SakinaKit
import Testing

struct PrayerAlertModeTests {
    private static let dhuhr = PrayerEvent(prayer: .dhuhr, time: Date(timeIntervalSince1970: 25_000))

    @Test(arguments: [
        (PrayerAlertMode.adhan, PrayerAlert.adhan(dhuhr), PrayerAlert.adhan(dhuhr)),
        (.silent, .adhan(dhuhr), .silent(dhuhr)),
        (.off, .adhan(dhuhr), nil),
        (.adhan, .lateNotice(dhuhr), .lateNotice(dhuhr)),
        (.silent, .lateNotice(dhuhr), .lateNotice(dhuhr)),
        (.off, .lateNotice(dhuhr), nil),
    ] as [(PrayerAlertMode, PrayerAlert, PrayerAlert?)])
    func decidesWhatToShow(mode: PrayerAlertMode, planned: PrayerAlert, shown: PrayerAlert?) {
        #expect(mode.alert(for: planned) == shown)
    }

    private let scheduler = PrayerScheduler(
        location: PrayerLocation(
            latitude: 30.0444, longitude: 31.2357,
            timeZoneID: "Africa/Cairo", countryCode: "EG", displayName: "Cairo"
        ),
        settings: PrayerSettings(preset: .egypt)
    )
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func switchingAPrayerOnLaterDoesNotReplayIt() throws {
        let next = try #require(scheduler.next(after: start))
        var planner = PrayerAlertPlanner(scheduler: scheduler, now: start)
        #expect(planner.alerts(mode: { _ in .off }, after: { $0.timerFired(at: next.time) }).isEmpty)

        let soonAfter = next.time.addingTimeInterval(20)
        #expect(planner.alerts(mode: { _ in .adhan }, after: { $0.timerFired(at: soonAfter) }).isEmpty)
        let scheduler = scheduler
        #expect(planner.alerts(mode: { _ in .adhan }, after: { $0.reschedule(scheduler, at: soonAfter) }).isEmpty)
        planner.sleep()
        let later = next.time.addingTimeInterval(300)
        #expect(planner.alerts(mode: { _ in .adhan }, after: { $0.wake(at: later) }).isEmpty)
    }

    @Test func appliesTheModeOfEachPlannedPrayer() throws {
        let first = try #require(scheduler.next(after: start))
        let second = try #require(scheduler.next(after: first.time))
        let third = try #require(scheduler.next(after: second.time))
        var planner = PrayerAlertPlanner(scheduler: scheduler, now: start)
        planner.sleep()
        let modes: [SakinaPrayer: PrayerAlertMode] = [first.prayer: .off, second.prayer: .silent, third.prayer: .silent]
        let mode = { modes[$0] ?? PrayerAlertMode.adhan }
        let beforeThird = third.time.addingTimeInterval(-60)
        #expect(planner.alerts(mode: mode, after: { $0.wake(at: beforeThird) }) == [.lateNotice(second)])
        #expect(planner.alerts(mode: mode, after: { $0.timerFired(at: third.time) }) == [.silent(third)])
    }
}

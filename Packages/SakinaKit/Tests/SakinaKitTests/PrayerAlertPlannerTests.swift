import Foundation
import SakinaKit
import Testing

struct PrayerAlertPlannerTests {
    private let cairo = PrayerLocation(
        latitude: 30.0444, longitude: 31.2357,
        timeZoneID: "Africa/Cairo", countryCode: "EG", displayName: "Cairo"
    )

    private func scheduler(dhuhrOffset: Int = 0) -> PrayerScheduler {
        PrayerScheduler(
            location: cairo,
            settings: PrayerSettings(preset: .egypt, offsetsMinutes: [.dhuhr: dhuhrOffset])
        )
    }

    private func date(_ day: Int, _ hour: Int, _ minute: Int = 0) throws -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: cairo.timeZoneID))
        return try #require(calendar.date(
            from: DateComponents(year: 2027, month: 1, day: day, hour: hour, minute: minute)
        ))
    }

    private func event(_ prayer: SakinaPrayer, _ day: Int) throws -> PrayerEvent {
        let start = try date(day, 0)
        return try #require(
            scheduler().missed(from: start, to: start.addingTimeInterval(86_400)).first { $0.prayer == prayer }
        )
    }

    private func planner(at now: Date) -> PrayerAlertPlanner {
        PrayerAlertPlanner(scheduler: scheduler(), now: now)
    }

    @Test func armsForTheNextPrayer() throws {
        #expect(try planner(at: date(15, 10)).nextFireDate(after: date(15, 10)) == event(.dhuhr, 15).time)
    }

    @Test func hasNothingToArmWithoutASchedule() throws {
        var planner = try PrayerAlertPlanner(scheduler: nil, now: date(15, 10))
        #expect(try planner.nextFireDate(after: date(15, 10)) == nil)
        #expect(try planner.timerFired(at: date(15, 23)).isEmpty)
    }

    @Test(arguments: [0.0, 5, 60])
    func playsAdhanWhenTheTimerIsOnTime(delay: TimeInterval) throws {
        let dhuhr = try event(.dhuhr, 15)
        var planner = try planner(at: date(15, 10))
        #expect(planner.timerFired(at: dhuhr.time.addingTimeInterval(delay)) == [.adhan(dhuhr)])
    }

    @Test(arguments: [61.0, 600])
    func givesASilentNoticeWhenTheTimerIsLate(delay: TimeInterval) throws {
        let dhuhr = try event(.dhuhr, 15)
        var planner = try planner(at: date(15, 10))
        #expect(planner.timerFired(at: dhuhr.time.addingTimeInterval(delay)) == [.lateNotice(dhuhr)])
    }

    @Test func waitsWhenTheTimerIsEarly() throws {
        let dhuhr = try event(.dhuhr, 15)
        var planner = try planner(at: date(15, 10))
        let early = dhuhr.time.addingTimeInterval(-0.5)
        #expect(planner.timerFired(at: early).isEmpty)
        #expect(planner.nextFireDate(after: early) == dhuhr.time)
        #expect(planner.timerFired(at: dhuhr.time) == [.adhan(dhuhr)])
    }

    @Test func reportsEveryPrayerMissedDuringSleepOnce() throws {
        var planner = try planner(at: date(15, 10))
        planner.sleep()
        #expect(try planner.wake(at: date(15, 16)) == [
            .lateNotice(event(.dhuhr, 15)), .lateNotice(event(.asr, 15)),
        ])
        #expect(try planner.wake(at: date(15, 16, 1)).isEmpty)
        #expect(try planner.timerFired(at: date(15, 16, 1)).isEmpty)
    }

    @Test(arguments: [0.0, 1, 5])
    func playsAdhanWhenWakingRightAtThePrayer(delay: TimeInterval) throws {
        var planner = try planner(at: date(15, 10))
        planner.sleep()
        let asr = try event(.asr, 15)
        #expect(try planner.wake(at: asr.time.addingTimeInterval(delay)) == [
            .lateNotice(event(.dhuhr, 15)), .adhan(asr),
        ])
    }

    @Test(arguments: [6.0, 20, 60, 61])
    func neverPlaysAnAdhanThatPassedDuringSleep(delay: TimeInterval) throws {
        var planner = try planner(at: date(15, 10))
        planner.sleep()
        let asr = try event(.asr, 15)
        #expect(try planner.wake(at: asr.time.addingTimeInterval(delay)) == [
            .lateNotice(event(.dhuhr, 15)), .lateNotice(asr),
        ])
    }

    @Test func playsTheNextAdhanAfterWaking() throws {
        var planner = try planner(at: date(15, 10))
        planner.sleep()
        #expect(try planner.wake(at: date(15, 13)) == [.lateNotice(event(.dhuhr, 15))])
        let asr = try event(.asr, 15)
        #expect(try planner.nextFireDate(after: date(15, 13)) == asr.time)
        #expect(planner.timerFired(at: asr.time) == [.adhan(asr)])
    }

    @Test func leavesEverythingToWakeWhileAsleep() throws {
        let dhuhr = try event(.dhuhr, 15)
        var planner = try planner(at: date(15, 10))
        planner.sleep()
        #expect(planner.timerFired(at: dhuhr.time).isEmpty)
        #expect(try planner.clockChanged(at: date(15, 13)).isEmpty)
        #expect(try planner.reschedule(scheduler(), at: date(15, 13)).isEmpty)
        #expect(try planner.nextFireDate(after: date(15, 13)) == nil)
        #expect(try planner.wake(at: date(15, 13)) == [.lateNotice(dhuhr)])
    }

    @Test func limitsNoticesAfterALongSleepToTheLastDay() throws {
        var planner = try planner(at: date(10, 10))
        planner.sleep()
        let alerts = try planner.wake(at: date(15, 10))
        #expect(alerts.count == 5)
        #expect(try alerts.last == .lateNotice(event(.fajr, 15)))
    }

    @Test func neverFollowsAnAdhanWithALateNotice() throws {
        let dhuhr = try event(.dhuhr, 15)
        var planner = try planner(at: date(15, 10))
        #expect(planner.timerFired(at: dhuhr.time) == [.adhan(dhuhr)])
        planner.sleep()
        #expect(planner.wake(at: dhuhr.time.addingTimeInterval(300)).isEmpty)
    }

    @Test func reportsAPrayerThatWasDueJustBeforeSleep() throws {
        let dhuhr = try event(.dhuhr, 15)
        var planner = try planner(at: date(15, 10))
        planner.sleep()
        #expect(planner.wake(at: dhuhr.time.addingTimeInterval(600)) == [.lateNotice(dhuhr)])
    }

    @Test func doesNotRepeatAnAlertGivenBeforeSleep() throws {
        let dhuhr = try event(.dhuhr, 15)
        var planner = try planner(at: date(15, 10))
        #expect(planner.timerFired(at: dhuhr.time) == [.adhan(dhuhr)])
        planner.sleep()
        #expect(planner.wake(at: dhuhr.time.addingTimeInterval(600)).isEmpty)
    }

    private func scheduler(latitude: Double, longitude: Double) -> PrayerScheduler {
        var location = cairo
        location.latitude = latitude
        location.longitude = longitude
        return PrayerScheduler(location: location, settings: PrayerSettings(preset: .egypt))
    }

    @Test func alertsAgainAfterCorrectingADistantCity() throws {
        let aswan = scheduler(latitude: 24.0889, longitude: 32.8998)
        let wrong = try #require(try aswan.next(after: date(15, 10)))
        var planner = try PrayerAlertPlanner(scheduler: aswan, now: date(15, 10))
        #expect(planner.timerFired(at: wrong.time) == [.adhan(wrong)])
        let dhuhr = try event(.dhuhr, 15)
        #expect(dhuhr.time > wrong.time.addingTimeInterval(60))
        #expect(planner.reschedule(nil, at: wrong.time.addingTimeInterval(20)).isEmpty)
        #expect(planner.reschedule(scheduler(), at: wrong.time.addingTimeInterval(30)).isEmpty)
        #expect(planner.timerFired(at: dhuhr.time) == [.adhan(dhuhr)])
    }

    @Test func doesNotRepeatAPrayerAfterASmallMove() throws {
        let dhuhr = try event(.dhuhr, 15)
        var planner = try planner(at: date(15, 10))
        #expect(planner.timerFired(at: dhuhr.time) == [.adhan(dhuhr)])
        let west = scheduler(latitude: 30.0444, longitude: 30.3)
        let moved = try #require(try west.next(after: date(15, 10)))
        #expect(moved.time > dhuhr.time.addingTimeInterval(60))
        #expect(planner.reschedule(west, at: dhuhr.time.addingTimeInterval(30)).isEmpty)
        #expect(planner.timerFired(at: moved.time).isEmpty)
    }

    @Test func doesNotRepeatAPrayerWhenItsOffsetMovesLater() throws {
        let dhuhr = try event(.dhuhr, 15)
        var planner = try planner(at: date(15, 10))
        #expect(planner.timerFired(at: dhuhr.time) == [.adhan(dhuhr)])
        let changed = dhuhr.time.addingTimeInterval(30)
        #expect(planner.reschedule(scheduler(dhuhrOffset: 10), at: changed).isEmpty)
        #expect(planner.timerFired(at: dhuhr.time.addingTimeInterval(600)).isEmpty)
    }

    @Test func doesNotRepeatAPrayerWhenTheClockMovesBack() throws {
        let dhuhr = try event(.dhuhr, 15)
        var planner = try planner(at: date(15, 10))
        #expect(planner.timerFired(at: dhuhr.time) == [.adhan(dhuhr)])
        #expect(try planner.clockChanged(at: date(15, 11)).isEmpty)
        #expect(planner.timerFired(at: dhuhr.time).isEmpty)
        let asr = try event(.asr, 15)
        #expect(planner.timerFired(at: asr.time) == [.adhan(asr)])
    }

    @Test func staysQuietWhenTheClockJumpsForward() throws {
        var planner = try planner(at: date(15, 10))
        #expect(try planner.clockChanged(at: date(15, 23)).isEmpty)
        #expect(try planner.nextFireDate(after: date(15, 23)) == event(.fajr, 16).time)
    }

    @Test func playsAdhanWhenASmallClockCorrectionCrossesThePrayer() throws {
        let dhuhr = try event(.dhuhr, 15)
        var planner = try planner(at: date(15, 10))
        #expect(planner.clockChanged(at: dhuhr.time.addingTimeInterval(3)) == [.adhan(dhuhr)])
        #expect(planner.timerFired(at: dhuhr.time.addingTimeInterval(4)).isEmpty)
    }

    @Test func doesNotReportAPrayerThatOnlyMovedIntoThePast() throws {
        let dhuhr = try event(.dhuhr, 15)
        var planner = try planner(at: date(15, 10))
        let before = dhuhr.time.addingTimeInterval(-300)
        #expect(planner.reschedule(scheduler(dhuhrOffset: -20), at: before).isEmpty)
        #expect(planner.timerFired(at: before.addingTimeInterval(1)).isEmpty)
    }

    @Test func settlesADuePrayerBeforeRescheduling() throws {
        let dhuhr = try event(.dhuhr, 15)
        var planner = try planner(at: date(15, 10))
        #expect(planner.reschedule(scheduler(dhuhrOffset: 10), at: dhuhr.time) == [.adhan(dhuhr)])
    }

    @Test func playsTheSamePrayerAgainTheNextDay() throws {
        var planner = try planner(at: date(15, 10))
        #expect(try planner.timerFired(at: event(.dhuhr, 15).time).count == 1)
        for prayer in [SakinaPrayer.asr, .maghrib, .isha] {
            _ = try planner.timerFired(at: event(prayer, 15).time)
        }
        _ = try planner.timerFired(at: event(.fajr, 16).time)
        let dhuhr = try event(.dhuhr, 16)
        #expect(planner.timerFired(at: dhuhr.time) == [.adhan(dhuhr)])
    }
}

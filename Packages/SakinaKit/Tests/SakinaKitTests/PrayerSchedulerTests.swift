import Foundation
import SakinaKit
import Testing

struct PrayerSchedulerTests {
    private let cairo = PrayerLocation(
        latitude: 30.0444, longitude: 31.2357,
        timeZoneID: "Africa/Cairo", countryCode: "EG", displayName: "Cairo"
    )
    private let istanbul = PrayerLocation(
        latitude: 41.0082, longitude: 28.9784,
        timeZoneID: "Europe/Istanbul", countryCode: "TR", displayName: "Istanbul"
    )
    private let settings = PrayerSettings(preset: .egypt)

    private var scheduler: PrayerScheduler {
        PrayerScheduler(location: cairo, settings: settings)
    }

    private func date(_ day: Int, _ hour: Int, _ minute: Int = 0) throws -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: cairo.timeZoneID))
        return try #require(calendar.date(
            from: DateComponents(year: 2027, month: 1, day: day, hour: hour, minute: minute)
        ))
    }

    private func event(
        _ prayer: SakinaPrayer,
        _ day: Int,
        at location: PrayerLocation? = nil
    ) throws -> PrayerEvent {
        let times = PrayerCalculator.times(
            on: DateComponents(year: 2027, month: 1, day: day),
            at: location ?? cairo,
            settings: settings
        ).times
        return PrayerEvent(prayer: prayer, time: try #require(times[prayer]))
    }

    @Test func testNextBeforeFajr() throws {
        #expect(try scheduler.next(after: date(15, 1)) == event(.fajr, 15))
    }

    @Test func testNextAfterIshaRollsToTomorrowFajr() throws {
        #expect(try scheduler.next(after: date(15, 23, 30)) == event(.fajr, 16))
    }

    @Test func testSunriseNeverNext() throws {
        let fajr = try event(.fajr, 15).time
        #expect(try scheduler.next(after: fajr) == event(.dhuhr, 15))
        #expect(try scheduler.next(after: fajr.addingTimeInterval(1)) == event(.dhuhr, 15))
    }

    @Test func testActivePrayerFollowsItsPeriod() throws {
        let sunrise = try event(.sunrise, 15).time
        let dhuhr = try event(.dhuhr, 15).time
        #expect(try scheduler.active(at: date(15, 1)) == .isha)
        #expect(try scheduler.active(at: event(.fajr, 15).time) == .fajr)
        #expect(scheduler.active(at: sunrise.addingTimeInterval(-1)) == .fajr)
        #expect(scheduler.active(at: sunrise) == nil)
        #expect(scheduler.active(at: dhuhr.addingTimeInterval(-1)) == nil)
        #expect(scheduler.active(at: dhuhr) == .dhuhr)
        #expect(try scheduler.active(at: date(15, 23, 30)) == .isha)
    }

    @Test func testCurrent() throws {
        let fajr = try event(.fajr, 15)
        let sunrise = try event(.sunrise, 15).time
        #expect(scheduler.current(at: fajr.time) == fajr)
        #expect(scheduler.current(at: sunrise.addingTimeInterval(60)) == fajr)
        #expect(try scheduler.current(at: date(15, 23, 30)) == event(.isha, 15))
        #expect(try scheduler.current(at: date(16, 1)) == nil)
    }

    @Test func testMissedAcrossSleep() throws {
        #expect(try scheduler.missed(from: date(15, 11), to: date(15, 16, 30))
            == [event(.dhuhr, 15), event(.asr, 15)])
        #expect(try scheduler.missed(from: date(15, 23), to: date(16, 6, 30))
            == [event(.fajr, 16)])
    }

    @Test func testMissedAcrossSeveralDays() throws {
        let missed = try scheduler.missed(from: date(15, 23), to: date(17, 6, 30))
        let expected = try [SakinaPrayer.fajr, .dhuhr, .asr, .maghrib, .isha].map { try event($0, 16) }
            + [event(.fajr, 17)]
        #expect(missed == expected)
    }

    @Test func testMissedBounds() throws {
        let dhuhr = try event(.dhuhr, 15)
        let before = dhuhr.time.addingTimeInterval(-60)
        #expect(scheduler.missed(from: before, to: dhuhr.time) == [dhuhr])
        #expect(scheduler.missed(from: dhuhr.time, to: dhuhr.time.addingTimeInterval(60)) == [])
        #expect(scheduler.missed(from: dhuhr.time, to: dhuhr.time) == [])
        #expect(scheduler.missed(from: dhuhr.time, to: before) == [])
    }

    @Test func testToday() throws {
        let day = DateComponents(year: 2027, month: 1, day: 15)
        #expect(try scheduler.today(at: date(15, 23, 30))
            == PrayerCalculator.times(on: day, at: cairo, settings: settings))
    }

    @Test func testTimeZoneChange() throws {
        let now = try date(15, 23, 30)
        let inCairo = scheduler
        let inIstanbul = PrayerScheduler(location: istanbul, settings: settings)
        #expect(inCairo.today(at: now).day.day == 15)
        #expect(inIstanbul.today(at: now).day.day == 16)
        let cairoNext = try #require(inCairo.next(after: now))
        let istanbulNext = try #require(inIstanbul.next(after: now))
        #expect(try cairoNext == event(.fajr, 16))
        #expect(try istanbulNext == event(.fajr, 16, at: istanbul))
        #expect(cairoNext.time != istanbulNext.time)
    }

    @Test(arguments: [
        (78.2232, 15.6267, "Arctic/Longyearbyen"),
        (30.0444, 31.2357, "Invalid/Zone"),
    ])
    func testNoTimesYieldsNothing(latitude: Double, longitude: Double, timeZoneID: String) throws {
        let scheduler = PrayerScheduler(
            location: PrayerLocation(
                latitude: latitude, longitude: longitude,
                timeZoneID: timeZoneID, countryCode: nil, displayName: timeZoneID
            ),
            settings: settings
        )
        let now = try date(15, 12)
        #expect(scheduler.next(after: now) == nil)
        #expect(scheduler.current(at: now) == nil)
        #expect(try scheduler.missed(from: now, to: date(18, 12)) == [])
        #expect(scheduler.today(at: now).times.isEmpty)
    }
}

import Foundation
import SakinaKit
import Testing

struct WorshipClockTests {
    private let zone: TimeZone
    private let scheduler = PrayerScheduler(
        location: PrayerLocation(
            latitude: 30.0444, longitude: 31.2357,
            timeZoneID: "Africa/Cairo", countryCode: "EG", displayName: "Cairo"
        ),
        settings: PrayerSettings(preset: .egypt)
    )

    init() throws {
        zone = try #require(TimeZone(identifier: "Africa/Cairo"))
    }

    private var clock: WorshipClock { WorshipClock(scheduler: scheduler, timeZone: zone) }
    private var unlocated: WorshipClock { WorshipClock(scheduler: nil, timeZone: zone) }

    private func date(_ text: String) throws -> Date {
        let parts = text.split { "- :".contains($0) }.compactMap { Int($0) }
        try #require(parts.count == 5)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        return try #require(calendar.date(from: DateComponents(
            year: parts[0], month: parts[1], day: parts[2], hour: parts[3], minute: parts[4]
        )))
    }

    private func time(_ prayer: SakinaPrayer, _ day: Int) throws -> Date {
        let times = try scheduler.times(onDayOf: date("2027-01-\(day) 12:00")).times
        return try #require(times[prayer])
    }

    @Test(arguments: [
        ("2027-01-15 00:30", "2027-01-14"), ("2027-01-15 05:19", "2027-01-14"),
        ("2027-01-15 05:22", "2027-01-15"), ("2027-01-15 23:59", "2027-01-15"),
    ])
    func dayRunsFromFajrToFajr(now: String, day: String) throws {
        #expect(try clock.day(at: date(now)).id == day)
    }

    @Test func theDayTurnsExactlyAtFajr() throws {
        let fajr = try time(.fajr, 15)
        #expect(clock.day(at: fajr.addingTimeInterval(-1)).id == "2027-01-14")
        #expect(clock.day(at: fajr).id == "2027-01-15")
        #expect(clock.day(at: fajr.addingTimeInterval(-1)) < clock.day(at: fajr))
    }

    @Test func ishaCanStillBeMarkedAfterMidnight() throws {
        let now = try date("2027-01-15 00:30")
        #expect(clock.openPrayers(at: now) == [.fajr, .dhuhr, .asr, .maghrib, .isha])
        #expect(clock.latestPrayer(at: now) == .isha)
    }

    @Test func onlyPrayersWhoseTimeHasComeAreOpen() throws {
        let now = try date("2027-01-15 13:00")
        #expect(clock.openPrayers(at: now) == [.fajr, .dhuhr])
        #expect(clock.latestPrayer(at: now) == .dhuhr)
        #expect(try clock.openPrayers(at: time(.asr, 15)) == [.fajr, .dhuhr, .asr])
    }

    @Test func aPrayerIsOpenOnlyOnTheDayItBelongsTo() throws {
        let fajr = try time(.fajr, 15)
        let ending = clock.day(at: fajr.addingTimeInterval(-1))
        #expect(clock.isOpen(.isha, on: ending, at: fajr.addingTimeInterval(-1)))
        #expect(!clock.isOpen(.isha, on: ending, at: fajr))
        #expect(!clock.isOpen(.fajr, on: ending, at: fajr))
        #expect(clock.isOpen(.fajr, on: clock.day(at: fajr), at: fajr))
        #expect(!clock.isOpen(.isha, on: clock.day(at: fajr), at: fajr))
    }

    @Test func sunriseIsNeverOpen() throws {
        let sunrise = try time(.sunrise, 15)
        #expect(clock.openPrayers(at: sunrise) == [.fajr])
        #expect(clock.latestPrayer(at: sunrise) == .fajr)
    }

    @Test func timesStayOnTheEndingDayUntilFajr() throws {
        #expect(try clock.times(at: date("2027-01-15 00:30"))?.day.day == 14)
        #expect(try clock.times(at: time(.fajr, 15))?.day.day == 15)
    }

    @Test func opensTheRightSet() throws {
        let asr = try time(.asr, 15)
        #expect(try clock.openingSet(at: time(.fajr, 15)) == .morning)
        #expect(clock.openingSet(at: asr.addingTimeInterval(-60)) == .morning)
        #expect(clock.openingSet(at: asr) == .evening)
        #expect(try clock.openingSet(at: date("2027-01-15 00:30")) == .evening)
    }

    @Test func withoutALocationTheDayChangesAtMidnight() throws {
        #expect(try unlocated.day(at: date("2027-01-14 23:59")).id == "2027-01-14")
        #expect(try unlocated.day(at: date("2027-01-15 00:01")).id == "2027-01-15")
        let now = try date("2027-01-15 13:00")
        #expect(unlocated.times(at: now) == nil)
        #expect(unlocated.openPrayers(at: now).isEmpty)
        #expect(unlocated.latestPrayer(at: now) == nil)
    }

    @Test(arguments: [
        ("2027-01-15 02:00", AdhkarSetID.evening), ("2027-01-15 04:59", AdhkarSetID.evening),
        ("2027-01-15 05:00", AdhkarSetID.morning), ("2027-01-15 14:59", AdhkarSetID.morning),
        ("2027-01-15 15:00", AdhkarSetID.evening),
    ])
    func withoutALocationEveningStartsAtThree(now: String, set: AdhkarSetID) throws {
        #expect(try unlocated.openingSet(at: date(now)) == set)
    }

    @Test func withoutFajrTheDayChangesAtMidnight() throws {
        let north = PrayerScheduler(
            location: PrayerLocation(
                latitude: 80, longitude: 31.2357,
                timeZoneID: "Africa/Cairo", countryCode: nil, displayName: "North"
            ),
            settings: PrayerSettings(preset: .egypt)
        )
        let clock = WorshipClock(scheduler: north, timeZone: zone)
        let now = try date("2027-06-15 00:30")
        #expect(clock.times(at: now)?.times.isEmpty == true)
        #expect(clock.day(at: now).id == "2027-06-15")
        #expect(clock.openPrayers(at: now).isEmpty)
        #expect(clock.openingSet(at: now) == .evening)
        #expect(try clock.nextChange(after: now) == date("2027-06-15 05:00"))
    }

    @Test func nextChangeIsTheNextPrayerFajrOrMidnight() throws {
        #expect(try clock.nextChange(after: date("2027-01-15 13:00")) == time(.asr, 15))
        #expect(try clock.nextChange(after: time(.asr, 15)) == time(.maghrib, 15))
        #expect(try clock.nextChange(after: date("2027-01-15 23:30")) == date("2027-01-16 00:00"))
        #expect(try clock.nextChange(after: date("2027-01-16 00:00")) == time(.fajr, 16))
    }

    @Test(arguments: [
        ("2027-01-15 00:00", "2027-01-15 05:00"), ("2027-01-15 05:00", "2027-01-15 15:00"),
        ("2027-01-15 15:00", "2027-01-16 00:00"),
    ])
    func nextChangeWithoutALocation(now: String, next: String) throws {
        #expect(try unlocated.nextChange(after: date(now)) == date(next))
    }

    @Test func daysAndMidnightHoldWhenTheClocksChange() throws {
        let evening = try date("2027-04-29 23:30")
        let midnight = unlocated.nextChange(after: evening)
        #expect(midnight == evening.addingTimeInterval(30 * 60))
        #expect(unlocated.day(at: midnight).id == "2027-04-30")
        #expect(scheduler.times(onDayOf: evening, addingDays: 1).day.day == 30)
        #expect(try scheduler.times(onDayOf: date("2027-05-01 00:30"), addingDays: -1).day.day == 30)
    }
}

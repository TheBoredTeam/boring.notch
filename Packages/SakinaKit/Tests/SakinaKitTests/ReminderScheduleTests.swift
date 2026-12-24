import Foundation
import SakinaKit
import Testing

struct ReminderScheduleTests {
    private func calendar(_ zone: String, _ identifier: Calendar.Identifier = .gregorian) throws -> Calendar {
        var calendar = Calendar(identifier: identifier)
        calendar.timeZone = try #require(TimeZone(identifier: zone))
        return calendar
    }

    private func style(_ zone: String) throws -> Date.VerbatimFormatStyle {
        Date.VerbatimFormatStyle(
            format: "\(year: .defaultDigits)-\(month: .twoDigits)-\(day: .twoDigits) \(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased)):\(minute: .twoDigits)",
            timeZone: try #require(TimeZone(identifier: zone)),
            calendar: Calendar(identifier: .gregorian)
        )
    }

    private func date(_ text: String, in zone: String) throws -> Date {
        let parts = text.split { "- :".contains($0) }.compactMap { Int($0) }
        try #require(parts.count == 5)
        return try #require(calendar(zone).date(from: DateComponents(
            year: parts[0], month: parts[1], day: parts[2], hour: parts[3], minute: parts[4]
        )))
    }

    private func next(
        _ schedule: ReminderSchedule, after text: String, in zone: String = "Africa/Cairo"
    ) throws -> String? {
        try schedule.next(after: date(text, in: zone), in: calendar(zone)).map { try style(zone).format($0) }
    }

    private func times(
        _ schedule: ReminderSchedule, from start: String, until end: String, in zone: String
    ) throws -> [Date] {
        let calendar = try calendar(zone)
        let end = try date(end, in: zone)
        var found: [Date] = []
        var now = try date(start, in: zone)
        while let next = schedule.next(after: now, in: calendar), next <= end, found.count < 500 {
            try #require(next > now)
            found.append(next)
            now = next
        }
        return found
    }

    @Test func offMeansNoDate() throws {
        #expect(try next(ReminderSchedule(), after: "2027-01-15 10:10") == nil)
        #expect(try next(ReminderSchedule(isOn: false, minutes: 0), after: "2027-01-15 10:10") == nil)
    }

    @Test func isOffAndEveryHalfHourFromNineToTwentyThreeAtFirst() {
        #expect(ReminderSchedule() == ReminderSchedule(isOn: false, minutes: 30, startHour: 9, endHour: 23))
    }

    @Test(arguments: [
        (30, "10:10", "10:30"), (30, "10:30", "11:00"), (30, "08:59", "09:00"), (30, "03:00", "09:00"),
        (15, "10:10", "10:15"), (15, "10:59", "11:00"), (60, "10:10", "11:00"),
        (120, "10:10", "11:00"), (120, "09:00", "11:00"), (120, "12:59", "13:00"),
    ])
    func firesOnTheIntervalFromTheStartHour(minutes: Int, now: String, expected: String) throws {
        let schedule = ReminderSchedule(isOn: true, minutes: minutes, startHour: 9, endHour: 23)
        #expect(try next(schedule, after: "2027-01-15 \(now)") == "2027-01-15 \(expected)")
    }

    @Test func aMomentAfterASlotWaitsForTheNextOne() throws {
        let schedule = ReminderSchedule(isOn: true, minutes: 30, startHour: 9, endHour: 23)
        let slot = try date("2027-01-15 10:30", in: "Africa/Cairo")
        let calendar = try calendar("Africa/Cairo")
        #expect(schedule.next(after: slot.addingTimeInterval(-0.001), in: calendar) == slot)
        #expect(schedule.next(after: slot.addingTimeInterval(1.5), in: calendar) == slot.addingTimeInterval(1800))
    }

    @Test func theEndHourItselfIsIncluded() throws {
        let schedule = ReminderSchedule(isOn: true, minutes: 30, startHour: 9, endHour: 23)
        #expect(try next(schedule, after: "2027-01-15 22:45") == "2027-01-15 23:00")
        #expect(try next(schedule, after: "2027-01-15 23:00") == "2027-01-16 09:00")
    }

    @Test func anIntervalThatMissesTheEndHourStopsBeforeIt() throws {
        let schedule = ReminderSchedule(isOn: true, minutes: 120, startHour: 9, endHour: 22)
        #expect(try next(schedule, after: "2027-01-15 21:00") == "2027-01-16 09:00")
    }

    @Test func hoursMayCrossMidnight() throws {
        let schedule = ReminderSchedule(isOn: true, minutes: 60, startHour: 20, endHour: 2)
        #expect(try next(schedule, after: "2027-01-15 23:30") == "2027-01-16 00:00")
        #expect(try next(schedule, after: "2027-01-16 02:00") == "2027-01-16 20:00")
        #expect(try next(schedule, after: "2027-01-16 12:00") == "2027-01-16 20:00")
    }

    @Test func equalHoursMeanAllDay() throws {
        let schedule = ReminderSchedule(isOn: true, minutes: 120, startHour: 9, endHour: 9)
        #expect(try next(schedule, after: "2027-01-15 09:00") == "2027-01-15 11:00")
        #expect(try next(schedule, after: "2027-01-15 23:30") == "2027-01-16 01:00")
        #expect(try next(schedule, after: "2027-01-16 07:00") == "2027-01-16 09:00")
        let zone = "Africa/Cairo"
        #expect(try times(schedule, from: "2027-01-15 09:00", until: "2027-01-16 09:00", in: zone).count == 12)
    }

    @Test func staysOnTheHourWhenTheClocksChange() throws {
        let night = ReminderSchedule(isOn: true, minutes: 60, startHour: 20, endHour: 2)
        #expect(try next(night, after: "2027-04-29 23:00") == "2027-04-30 01:00")
        #expect(try next(night, after: "2027-04-30 01:00") == "2027-04-30 02:00")
        let day = ReminderSchedule(isOn: true, minutes: 120, startHour: 9, endHour: 23)
        #expect(try next(day, after: "2027-04-29 23:00") == "2027-04-30 09:00")
        #expect(try next(day, after: "2027-04-30 09:00") == "2027-04-30 11:00")
    }

    @Test func aStartHourThatTheClocksSkipIsLeftOutThatDay() throws {
        let schedule = ReminderSchedule(isOn: true, minutes: 120, startHour: 0, endHour: 1)
        #expect(try next(schedule, after: "2027-04-29 00:00") == "2027-05-01 00:00")
    }

    @Test(arguments: ["Africa/Cairo", "Asia/Kathmandu", "Australia/Lord_Howe", "America/New_York"])
    func everySlotOfAYearIsOnTheIntervalAndInsideTheHours(zone: String) throws {
        let calendar = try calendar(zone)
        for schedule in [
            ReminderSchedule(isOn: true, minutes: 120, startHour: 9, endHour: 23),
            ReminderSchedule(isOn: true, minutes: 60, startHour: 20, endHour: 2),
        ] {
            var now = try date("2027-01-01 12:00", in: zone)
            let end = try date("2028-01-01 12:00", in: zone)
            var count = 0
            while now < end {
                let slot = try #require(schedule.next(after: now, in: calendar))
                try #require(slot > now)
                let time = calendar.dateComponents([.hour, .minute, .second], from: slot)
                let hour = try #require(time.hour)
                #expect(time.minute == 0 && time.second == 0)
                #expect((hour - schedule.startHour + 24) % 24 * 60 % schedule.minutes == 0)
                #expect((hour - schedule.startHour + 24) % 24 <= (schedule.endHour - schedule.startHour + 24) % 24)
                now = slot
                count += 1
            }
            #expect(abs(count - 365 * (schedule.minutes == 120 ? 8 : 7)) <= 2)
        }
    }

    @Test func theUsersOwnCalendarDoesNotMatter() throws {
        let schedule = ReminderSchedule(isOn: true, minutes: 30, startHour: 9, endHour: 23)
        let now = try date("2027-01-15 23:00", in: "Asia/Riyadh")
        let expected = try date("2027-01-16 09:00", in: "Asia/Riyadh")
        #expect(schedule.next(after: now, in: try calendar("Asia/Riyadh", .islamicUmmAlQura)) == expected)
    }

    @Test(arguments: [0, -30, 1, 7, 45, 1440, Int.max, Int.min])
    func anIntervalThatIsNotOfferedCountsAsTheDefault(minutes: Int) throws {
        var schedule = ReminderSchedule(isOn: true)
        schedule.minutes = minutes
        #expect(try next(schedule, after: "2027-01-15 10:10") == "2027-01-15 10:30")
    }

    @Test(arguments: [-1, 24, 99, Int.max, Int.min])
    func anHourOutsideTheDayCountsAsTheDefault(hour: Int) throws {
        var schedule = ReminderSchedule(isOn: true)
        schedule.startHour = hour
        schedule.endHour = hour
        #expect(try next(schedule, after: "2027-01-15 08:00") == "2027-01-15 09:00")
        #expect(try next(schedule, after: "2027-01-15 23:00") == "2027-01-16 09:00")
    }

    @Test func aStoredScheduleComesBackTheSame() throws {
        let schedule = ReminderSchedule(isOn: true, minutes: 120, startHour: 0, endHour: 5)
        let data = try JSONEncoder().encode(schedule)
        #expect(try JSONDecoder().decode(ReminderSchedule.self, from: data) == schedule)
    }

    @Test(arguments: [
        (#"{"isOn":true,"minutes":0,"startHour":9,"endHour":23}"#, ReminderSchedule(isOn: true)),
        (#"{"isOn":true,"minutes":15,"startHour":-1,"endHour":24}"#, ReminderSchedule(isOn: true, minutes: 15)),
        (#"{"isOn":true,"minutes":"often","startHour":8}"#, ReminderSchedule(isOn: true, startHour: 8)),
        (#"{"minutes":60}"#, ReminderSchedule(minutes: 60)),
        ("{}", ReminderSchedule()),
    ])
    func aStoredValueThatIsNotOfferedBecomesTheDefault(json: String, expected: ReminderSchedule) throws {
        #expect(try JSONDecoder().decode(ReminderSchedule.self, from: Data(json.utf8)) == expected)
    }
}

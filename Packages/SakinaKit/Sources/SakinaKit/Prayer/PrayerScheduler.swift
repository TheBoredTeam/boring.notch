import Foundation

public struct PrayerEvent: Equatable, Sendable {
    public let prayer: SakinaPrayer
    public let time: Date

    public init(prayer: SakinaPrayer, time: Date) {
        self.prayer = prayer
        self.time = time
    }
}

public struct PrayerScheduler: Sendable {
    let location: PrayerLocation
    private let settings: PrayerSettings

    public init(location: PrayerLocation, settings: PrayerSettings) {
        self.location = location
        self.settings = settings
    }

    public func next(after now: Date) -> PrayerEvent? {
        events(from: now, dayOffset: -1, to: now, dayOffset: 2)
            .first { $0.time > now }
    }

    public func current(at now: Date) -> PrayerEvent? {
        events(in: today(at: now))
            .filter { $0.time <= now }
            .max { $0.time < $1.time }
    }

    public func active(at now: Date) -> SakinaPrayer? {
        guard let latest = events(from: now, dayOffset: -1, to: now, dayOffset: 0)
            .last(where: { $0.time <= now })
        else { return nil }
        if latest.prayer == .fajr, let sunrise = today(at: now).times[.sunrise], sunrise <= now {
            return nil
        }
        return latest.prayer
    }

    public func missed(from sleepStart: Date, to wake: Date) -> [PrayerEvent] {
        guard wake > sleepStart else { return [] }
        return events(from: sleepStart, dayOffset: -1, to: wake, dayOffset: 1)
            .filter { $0.time > sleepStart && $0.time <= wake }
    }

    public func today(at now: Date) -> DayPrayerTimes {
        times(onDayOf: now)
    }

    public func times(onDayOf date: Date, addingDays offset: Int = 0) -> DayPrayerTimes {
        let start = noon(of: date)
        return times(on: calendar.date(byAdding: .day, value: offset, to: start) ?? start)
    }

    private var timeZone: TimeZone? {
        TimeZone(identifier: location.timeZoneID)
    }

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone ?? .gmt
        return calendar
    }

    private func noon(of date: Date) -> Date {
        calendar.date(bySettingHour: 12, minute: 0, second: 0, of: date) ?? date
    }

    private func times(on date: Date) -> DayPrayerTimes {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        let day = DateComponents(year: parts.year, month: parts.month, day: parts.day)
        guard timeZone != nil else { return DayPrayerTimes(day: day, times: [:]) }
        return PrayerCalculator.times(on: day, at: location, settings: settings)
    }

    private func events(in day: DayPrayerTimes) -> [PrayerEvent] {
        day.times
            .filter { $0.key != .sunrise }
            .map { PrayerEvent(prayer: $0.key, time: $0.value) }
    }

    private func events(
        from start: Date,
        dayOffset startOffset: Int,
        to end: Date,
        dayOffset endOffset: Int
    ) -> [PrayerEvent] {
        guard
            var day = calendar.date(byAdding: .day, value: startOffset, to: noon(of: start)),
            let lastDay = calendar.date(byAdding: .day, value: endOffset, to: noon(of: end))
        else { return [] }

        var result: [PrayerEvent] = []
        while day <= lastDay {
            result += events(in: times(on: day))
            guard let following = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = following
        }
        return result.sorted { $0.time < $1.time }
    }
}

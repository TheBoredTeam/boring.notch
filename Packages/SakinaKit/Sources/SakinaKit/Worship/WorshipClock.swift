import Foundation

public struct WorshipDay: Hashable, Comparable, Sendable {
    public let id: String

    public static func < (lhs: WorshipDay, rhs: WorshipDay) -> Bool {
        lhs.id < rhs.id
    }
}

public enum AdhkarSetID: String, CaseIterable, Codable, Sendable {
    case morning, evening, afterPrayer, mine
}

public struct WorshipClock: Sendable {
    private static let morningHour = 5
    private static let eveningHour = 15

    private let scheduler: PrayerScheduler?
    private let calendar: Calendar

    public init(scheduler: PrayerScheduler?, timeZone: TimeZone) {
        self.scheduler = scheduler
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        self.calendar = calendar
    }

    public func day(at now: Date) -> WorshipDay {
        let parts = times(at: now)?.day ?? calendar.dateComponents([.year, .month, .day], from: now)
        return WorshipDay(id: String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0))
    }

    public func times(at now: Date) -> DayPrayerTimes? {
        guard let scheduler else { return nil }
        let today = scheduler.times(onDayOf: now)
        if let fajr = today.times[.fajr], now < fajr {
            return scheduler.times(onDayOf: now, addingDays: -1)
        }
        return today
    }

    public func openPrayers(at now: Date) -> Set<SakinaPrayer> {
        Set(passedPrayers(at: now).keys)
    }

    public func isOpen(_ prayer: SakinaPrayer, on day: WorshipDay, at now: Date) -> Bool {
        day == self.day(at: now) && openPrayers(at: now).contains(prayer)
    }

    public func latestPrayer(at now: Date) -> SakinaPrayer? {
        passedPrayers(at: now).max { $0.value < $1.value }?.key
    }

    public func openingSet(at now: Date) -> AdhkarSetID {
        if let asr = times(at: now)?.times[.asr] {
            return now < asr ? .morning : .evening
        }
        let hour = calendar.component(.hour, from: now)
        return (Self.morningHour..<Self.eveningHour).contains(hour) ? .morning : .evening
    }

    public func nextChange(after now: Date) -> Date {
        var candidates: [Date] = []
        if let scheduler {
            for offset in -1...1 {
                candidates += scheduler.times(onDayOf: now, addingDays: offset).times
                    .filter { $0.key != .sunrise }
                    .map(\.value)
            }
        }
        if times(at: now)?.times[.asr] == nil {
            candidates += [Self.morningHour, Self.eveningHour].compactMap {
                calendar.nextDate(after: now, matching: DateComponents(hour: $0), matchingPolicy: .nextTime)
            }
        }
        let midnight = calendar.dateInterval(of: .day, for: now)?.end ?? now.addingTimeInterval(86400)
        return candidates.filter { $0 > now }.reduce(midnight, min)
    }

    private func passedPrayers(at now: Date) -> [SakinaPrayer: Date] {
        times(at: now)?.times.filter { $0.key != .sunrise && $0.value <= now } ?? [:]
    }
}

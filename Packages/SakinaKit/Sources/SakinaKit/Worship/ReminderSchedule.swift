import Foundation

public struct ReminderSchedule: Codable, Equatable, Sendable {
    public static let minuteChoices = [15, 30, 60, 120]

    private static let quarterHour: TimeInterval = 15 * 60
    private static let searchLimit: TimeInterval = 3 * 24 * 60 * 60

    public var isOn: Bool
    public var minutes: Int
    public var startHour: Int
    public var endHour: Int

    public init(isOn: Bool = false, minutes: Int = 30, startHour: Int = 9, endHour: Int = 23) {
        self.isOn = isOn
        self.minutes = minutes
        self.startHour = startHour
        self.endHour = endHour
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        let standard = ReminderSchedule()
        self = ReminderSchedule(
            isOn: (try? values.decode(Bool.self, forKey: .isOn)) ?? standard.isOn,
            minutes: (try? values.decode(Int.self, forKey: .minutes)) ?? standard.minutes,
            startHour: (try? values.decode(Int.self, forKey: .startHour)) ?? standard.startHour,
            endHour: (try? values.decode(Int.self, forKey: .endHour)) ?? standard.endHour
        ).valid
    }

    public func next(after now: Date, in calendar: Calendar) -> Date? {
        guard isOn, let hour = calendar.dateInterval(of: .hour, for: now) else { return nil }
        let schedule = valid
        return stride(from: Self.quarterHour, through: Self.searchLimit, by: Self.quarterHour).lazy
            .map { hour.start.addingTimeInterval($0) }
            .first { $0 > now && schedule.hasSlot(at: $0, in: calendar) }
    }

    private var valid: ReminderSchedule {
        let standard = ReminderSchedule()
        let hours = 0..<24
        return ReminderSchedule(
            isOn: isOn,
            minutes: Self.minuteChoices.contains(minutes) ? minutes : standard.minutes,
            startHour: hours.contains(startHour) ? startHour : standard.startHour,
            endHour: hours.contains(endHour) ? endHour : standard.endHour
        )
    }

    private func hasSlot(at date: Date, in calendar: Calendar) -> Bool {
        let time = calendar.dateComponents([.hour, .minute], from: date)
        guard let hour = time.hour, let minute = time.minute else { return false }
        let hoursOpen = startHour == endHour ? 24 : (endHour - startHour + 24) % 24
        let minutesOpen = (hour - startHour + 24) % 24 * 60 + minute
        return minutesOpen <= hoursOpen * 60 && minutesOpen.isMultiple(of: minutes)
    }
}

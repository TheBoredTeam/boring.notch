import Foundation

public enum HijriDate {
    public static func components(
        for date: Date,
        timeZone: TimeZone,
        dayOffset: Int = 0
    ) -> (year: Int, month: Int, day: Int) {
        let parts = calendar(in: timeZone).dateComponents(
            [.year, .month, .day],
            from: shifted(date, by: dayOffset, in: timeZone)
        )
        return (parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    public static func string(
        for date: Date,
        timeZone: TimeZone,
        locale: Locale,
        dayOffset: Int = 0
    ) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.calendar = calendar(in: timeZone)
        formatter.timeZone = timeZone
        formatter.dateFormat = "d MMMM y G"
        return formatter.string(from: shifted(date, by: dayOffset, in: timeZone))
    }

    private static func calendar(in timeZone: TimeZone) -> Calendar {
        var calendar = Calendar(identifier: .islamicUmmAlQura)
        calendar.timeZone = timeZone
        return calendar
    }

    private static func shifted(_ date: Date, by days: Int, in timeZone: TimeZone) -> Date {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = timeZone
        return gregorian.date(byAdding: .day, value: days, to: date) ?? date
    }
}

import Foundation

public struct PrayerTimeText: Sendable {
    public let locale: Locale
    private let timeZone: TimeZone

    public init(language: String, region: Locale, timeZone: TimeZone) {
        var components = Locale.Components(identifier: language)
        components.region = region.region
        components.hourCycle = region.hourCycle
        if components.languageComponents.languageCode == .arabic, !Self.usesArabic(region.region) {
            components.numberingSystem = Locale.NumberingSystem("arab")
        }
        locale = Locale(components: components)
        self.timeZone = timeZone
    }

    public func time(_ date: Date) -> String {
        date.formatted(style.hour(.defaultDigits(amPM: .abbreviated)).minute())
    }

    public func shortTime(_ date: Date) -> String {
        date.formatted(Date.VerbatimFormatStyle(
            format: usesTwelveHours
                ? "\(hour: .defaultDigits(clock: .twelveHour, hourCycle: .oneBased)):\(minute: .twoDigits)"
                : "\(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased)):\(minute: .twoDigits)",
            locale: locale,
            timeZone: timeZone,
            calendar: Calendar(identifier: .gregorian)
        ))
    }

    public func countdown(_ interval: TimeInterval) -> String {
        Duration.seconds(max(0, interval.rounded(.up)))
            .formatted(.time(pattern: .hourMinuteSecond(padHourToLength: 2)).locale(locale))
    }

    private static func usesArabic(_ region: Locale.Region?) -> Bool {
        guard let region else { return false }
        return Locale.availableIdentifiers.contains("ar_\(region.identifier)")
    }

    private var usesTwelveHours: Bool {
        [.oneToTwelve, .zeroToEleven].contains(locale.hourCycle)
    }

    private var style: Date.FormatStyle {
        Date.FormatStyle(locale: locale, timeZone: timeZone)
    }
}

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

    public func hour(_ hour: Int) -> String {
        let style = Date.FormatStyle(locale: locale, timeZone: .gmt)
        let date = Date(timeIntervalSinceReferenceDate: TimeInterval(hour * 60 * 60))
        return date.formatted(
            usesTwelveHours ? style.hour(.defaultDigits(amPM: .abbreviated)) : style.hour().minute()
        )
    }

    public func countdown(_ interval: TimeInterval) -> String {
        Duration.seconds(max(0, interval.rounded(.up)))
            .formatted(.time(pattern: .hourMinuteSecond(padHourToLength: 2)).locale(locale))
    }

    public func playbackTime(_ place: TimeInterval) -> String {
        let seconds = place.isFinite ? max(0, place.rounded(.down)) : 0
        return Duration.seconds(seconds)
            .formatted(.time(pattern: seconds < 3600 ? .minuteSecond : .hourMinuteSecond).locale(locale))
    }

    public func number(_ value: Int) -> String {
        value.formatted(.number.grouping(.never).locale(locale))
    }

    public func digits(in text: String) -> String {
        text.map { character in
            character.isASCII ? character.wholeNumberValue.map(number) ?? String(character) : String(character)
        }
        .joined()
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

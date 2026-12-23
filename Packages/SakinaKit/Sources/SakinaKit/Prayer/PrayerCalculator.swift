import Adhan
import Foundation

public enum SakinaPrayer: String, CaseIterable, Codable, Sendable {
    case fajr, sunrise, dhuhr, asr, maghrib, isha
}

public struct PrayerSettings: Codable, Equatable, Sendable {
    public var preset: PrayerMethodPreset
    public var hanafiAsr: Bool
    public var offsetsMinutes: [SakinaPrayer: Int]

    public init(
        preset: PrayerMethodPreset = .muslimWorldLeague,
        hanafiAsr: Bool = false,
        offsetsMinutes: [SakinaPrayer: Int] = [:]
    ) {
        self.preset = preset
        self.hanafiAsr = hanafiAsr
        self.offsetsMinutes = offsetsMinutes
    }
}

public struct PrayerLocation: Codable, Equatable, Sendable {
    public var latitude: Double
    public var longitude: Double
    public var timeZoneID: String
    public var countryCode: String?
    public var displayName: String

    public init(
        latitude: Double,
        longitude: Double,
        timeZoneID: String,
        countryCode: String?,
        displayName: String
    ) {
        self.latitude = latitude
        self.longitude = longitude
        self.timeZoneID = timeZoneID
        self.countryCode = countryCode
        self.displayName = displayName
    }

    public func nearest(in cities: [PrayerLocation], withinKilometers limit: Double) -> PrayerLocation? {
        cities
            .filter { $0.timeZoneID == timeZoneID }
            .map { (city: $0, distance: kilometers(to: $0)) }
            .filter { $0.distance <= limit }
            .min { $0.distance < $1.distance }?
            .city
    }

    func kilometers(to other: PrayerLocation) -> Double {
        let radians = Double.pi / 180
        let latitudes = (latitude * radians, other.latitude * radians)
        let halfLatitude = sin((latitudes.1 - latitudes.0) / 2)
        let halfLongitude = sin((other.longitude - longitude) * radians / 2)
        let chord = halfLatitude * halfLatitude
            + cos(latitudes.0) * cos(latitudes.1) * halfLongitude * halfLongitude
        return 2 * 6371 * asin(min(1, chord.squareRoot()))
    }
}

public struct DayPrayerTimes: Equatable, Sendable {
    public let day: DateComponents
    public let times: [SakinaPrayer: Date]

    public init(day: DateComponents, times: [SakinaPrayer: Date]) {
        self.day = day
        self.times = times
    }
}

public enum PrayerCalculator {
    public static func times(
        on day: DateComponents,
        at location: PrayerLocation,
        settings: PrayerSettings
    ) -> DayPrayerTimes {
        let coordinates = Coordinates(latitude: location.latitude, longitude: location.longitude)

        var parameters = isRamadan(day, at: location)
            ? settings.preset.ramadanParameters
            : settings.preset.parameters
        parameters.madhab = settings.hanafiAsr ? .hanafi : .shafi
        parameters.highLatitudeRule = HighLatitudeRule.recommended(for: coordinates)
        parameters.adjustments = combined(parameters.adjustments, with: settings.offsetsMinutes)
        var fajrParameters = parameters
        fajrParameters.rounding = settings.preset.fajrRounding(inMonth: day.month)

        guard
            let solarDay = solarDay(for: day, at: location),
            let prayers = PrayerTimes(coordinates: coordinates, date: solarDay, calculationParameters: parameters),
            let fajr = fajrParameters.rounding == parameters.rounding
                ? prayers.fajr
                : PrayerTimes(coordinates: coordinates, date: solarDay, calculationParameters: fajrParameters)?.fajr
        else {
            return DayPrayerTimes(day: day, times: [:])
        }

        if settings.preset == .turkey,
            let times = diyanetTimes(
                on: solarDay, at: location, parameters: parameters, offsetsMinutes: settings.offsetsMinutes
            ) {
            return DayPrayerTimes(day: day, times: times)
        }

        return DayPrayerTimes(day: day, times: [
            .fajr: fajr,
            .sunrise: prayers.sunrise,
            .dhuhr: prayers.dhuhr,
            .asr: prayers.asr,
            .maghrib: prayers.maghrib,
            .isha: prayers.isha,
        ])
    }

    private static func diyanetTimes(
        on solarDay: DateComponents,
        at location: PrayerLocation,
        parameters: CalculationParameters,
        offsetsMinutes: [SakinaPrayer: Int]
    ) -> [SakinaPrayer: Date]? {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = .gmt
        guard let midnight = utc.date(from: solarDay) else { return nil }
        return DiyanetSolver(midnightUTC: midnight, latitude: location.latitude, longitude: location.longitude)
            .times(parameters: parameters, offsetsMinutes: offsetsMinutes)
    }

    private static func combined(
        _ preset: PrayerAdjustments,
        with offsets: [SakinaPrayer: Int]
    ) -> PrayerAdjustments {
        PrayerAdjustments(
            fajr: preset.fajr + (offsets[.fajr] ?? 0),
            sunrise: preset.sunrise + (offsets[.sunrise] ?? 0),
            dhuhr: preset.dhuhr + (offsets[.dhuhr] ?? 0),
            asr: preset.asr + (offsets[.asr] ?? 0),
            maghrib: preset.maghrib + (offsets[.maghrib] ?? 0),
            isha: preset.isha + (offsets[.isha] ?? 0)
        )
    }

    private static func isRamadan(_ day: DateComponents, at location: PrayerLocation) -> Bool {
        guard let noon = localNoon(of: day, at: location) else { return false }
        return HijriDate.components(for: noon, timeZone: timeZone(of: location)).month == 9
    }

    private static func timeZone(of location: PrayerLocation) -> TimeZone {
        TimeZone(identifier: location.timeZoneID) ?? .gmt
    }

    private static func localNoon(of day: DateComponents, at location: PrayerLocation) -> Date? {
        var local = Calendar(identifier: .gregorian)
        local.timeZone = timeZone(of: location)
        return local.date(from: DateComponents(year: day.year, month: day.month, day: day.day, hour: 12))
    }

    private static func solarDay(for day: DateComponents, at location: PrayerLocation) -> DateComponents? {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = .gmt

        guard let localNoon = localNoon(of: day, at: location) else { return nil }
        let meanSolarNoon = localNoon.addingTimeInterval(location.longitude / 15 * 3600)
        return utc.dateComponents([.year, .month, .day], from: meanSolarNoon)
    }
}

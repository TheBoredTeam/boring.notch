import Adhan
import Foundation
@testable import SakinaKit
import Testing

struct DiyanetSolverTests {
    private struct Timetable: Decodable {
        let city: String
        let lat: Double
        let lon: Double
        let tz: String
        let source: String
        let retrieved: String
        let rows: [String]
    }

    private let istanbul = PrayerLocation(
        latitude: 41.0082, longitude: 28.9784,
        timeZoneID: "Europe/Istanbul", countryCode: "TR", displayName: "Istanbul"
    )
    private let midsummer = DateComponents(year: 2027, month: 6, day: 21)

    private func timetable(_ city: String) throws -> Timetable {
        let url = try #require(Bundle.module.url(
            forResource: "diyanet-sample-2027", withExtension: "json", subdirectory: "Fixtures"
        ))
        let all = try JSONDecoder().decode([Timetable].self, from: Data(contentsOf: url))
        return try #require(all.first { $0.city == city })
    }

    private func calendar(_ timeZoneID: String) throws -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: timeZoneID))
        return calendar
    }

    private func daysOf2027() throws -> [DateComponents] {
        let utc = try calendar("UTC")
        return try (1...365).map { ordinal in
            let date = try #require(utc.date(from: DateComponents(year: 2027, month: 1, day: ordinal)))
            return utc.dateComponents([.year, .month, .day], from: date)
        }
    }

    private func adhanTimes(
        on day: DateComponents,
        at location: PrayerLocation
    ) throws -> [SakinaPrayer: Date] {
        let coordinates = Coordinates(latitude: location.latitude, longitude: location.longitude)
        var parameters = CalculationMethod.turkey.params
        parameters.highLatitudeRule = HighLatitudeRule.recommended(for: coordinates)
        let times = try #require(
            PrayerTimes(coordinates: coordinates, date: day, calculationParameters: parameters)
        )
        return [
            .fajr: times.fajr, .sunrise: times.sunrise, .dhuhr: times.dhuhr,
            .asr: times.asr, .maghrib: times.maghrib, .isha: times.isha,
        ]
    }

    @Test(arguments: ["Istanbul", "Ankara", "Van"])
    func testMatchesOfficialSampleDays(city: String) throws {
        let table = try timetable(city)
        let calendar = try calendar(table.tz)
        let location = PrayerLocation(
            latitude: table.lat, longitude: table.lon,
            timeZoneID: table.tz, countryCode: "TR", displayName: table.city
        )
        var dates: Set<String> = []
        var misses: [String] = []
        var missedDays: Set<String> = []

        for row in table.rows {
            let columns = row.split(separator: " ").map(String.init)
            try #require(columns.count == 7)
            let date = columns[0].split(separator: "-").compactMap { Int($0) }
            try #require(date.count == 3 && date[0] == 2027)
            dates.insert(columns[0])
            let day = DateComponents(year: date[0], month: date[1], day: date[2])
            let result = PrayerCalculator.times(on: day, at: location, settings: PrayerSettings(preset: .turkey))

            for (prayer, official) in zip(SakinaPrayer.allCases, columns.dropFirst()) {
                let clock = official.split(separator: ":").compactMap { Int($0) }
                try #require(clock.count == 2)
                let expected = try #require(calendar.date(from: DateComponents(
                    year: date[0], month: date[1], day: date[2], hour: clock[0], minute: clock[1]
                )))
                let delta = try #require(result.times[prayer]).timeIntervalSince(expected)
                if abs(delta) > 60 {
                    misses.append("\(columns[0]) \(prayer.rawValue) \(Int(delta)) s")
                    missedDays.insert(columns[0])
                }
            }
        }

        #expect(dates.count == 14)
        #expect(
            misses.isEmpty,
            "\(city): \(misses.count) values on \(missedDays.count) days over 60 s: \(misses.joined(separator: ", "))"
        )
    }

    @Test func testHanafiAsrIsLaterThanStandard() throws {
        for day in try daysOf2027() {
            let standard = PrayerCalculator.times(on: day, at: istanbul, settings: PrayerSettings(preset: .turkey))
            let hanafi = PrayerCalculator.times(
                on: day, at: istanbul,
                settings: PrayerSettings(preset: .turkey, hanafiAsr: true)
            )
            let gap = try #require(hanafi.times[.asr]).timeIntervalSince(#require(standard.times[.asr]))
            #expect(gap > 30 * 60 && gap < 90 * 60)
            #expect(hanafi.times.filter { $0.key != .asr } == standard.times.filter { $0.key != .asr })
        }
    }

    @Test(arguments: SakinaPrayer.allCases)
    func testOffsetShiftsOnlyItsPrayerExactly(prayer: SakinaPrayer) throws {
        let base = PrayerCalculator.times(on: midsummer, at: istanbul, settings: PrayerSettings(preset: .turkey))
        let shifted = PrayerCalculator.times(
            on: midsummer, at: istanbul,
            settings: PrayerSettings(preset: .turkey, offsetsMinutes: [prayer: 2])
        )
        for other in SakinaPrayer.allCases {
            let shift = try #require(shifted.times[other]).timeIntervalSince(#require(base.times[other]))
            #expect(shift == (other == prayer ? 120 : 0))
        }
    }

    @Test func testMidsummerOrderingInIstanbul() throws {
        let result = PrayerCalculator.times(on: midsummer, at: istanbul, settings: PrayerSettings(preset: .turkey))
        let ordered = try SakinaPrayer.allCases.map { try #require(result.times[$0]) }
        #expect(zip(ordered, ordered.dropFirst()).allSatisfy { $0 < $1 })
    }

    @Test(arguments: [35.8, 37, 38, 39, 40, 41, 42.2, 45, 48, -48])
    func testNeverFallsBackUpToLatitude48(latitude: Double) throws {
        let utc = try calendar("UTC")
        for madhab in [Madhab.shafi, .hanafi] {
            var parameters = PrayerMethodPreset.turkey.parameters
            parameters.madhab = madhab
            for day in try daysOf2027() {
                let midnight = try #require(utc.date(from: day))
                let solver = DiyanetSolver(midnightUTC: midnight, latitude: latitude, longitude: 35)
                #expect(solver.times(parameters: parameters, offsetsMinutes: [:]) != nil)
            }
        }
    }

    @Test func testHighLatitudeKeepsAdhanTimesAllYear() throws {
        let oslo = PrayerLocation(
            latitude: 59.9139, longitude: 10.7522,
            timeZoneID: "Europe/Oslo", countryCode: "NO", displayName: "Oslo"
        )
        for day in try daysOf2027() {
            let result = PrayerCalculator.times(on: day, at: oslo, settings: PrayerSettings(preset: .turkey))
            #expect(result.times == (try adhanTimes(on: day, at: oslo)))
        }
    }

    @Test func testPolarDayHasNoTimes() {
        let tromso = PrayerLocation(
            latitude: 69.6492, longitude: 18.9553,
            timeZoneID: "Europe/Oslo", countryCode: "NO", displayName: "Tromso"
        )
        let result = PrayerCalculator.times(on: midsummer, at: tromso, settings: PrayerSettings(preset: .turkey))
        #expect(result.times.isEmpty)
    }

    @Test(arguments: [
        (1.87, -157.43, "Pacific/Kiritimati"),
        (-13.83, -171.76, "Pacific/Apia"),
        (21.31, -157.86, "Pacific/Honolulu"),
        (-36.85, 174.76, "Pacific/Auckland"),
    ])
    func testFarZonesKeepRequestedLocalDay(latitude: Double, longitude: Double, timeZoneID: String) throws {
        let location = PrayerLocation(
            latitude: latitude, longitude: longitude,
            timeZoneID: timeZoneID, countryCode: nil, displayName: timeZoneID
        )
        let local = try calendar(timeZoneID)
        for day in try daysOf2027() {
            let result = PrayerCalculator.times(on: day, at: location, settings: PrayerSettings(preset: .turkey))
            #expect(result.times.count == SakinaPrayer.allCases.count)
            for date in result.times.values {
                #expect(local.dateComponents([.year, .month, .day], from: date) == day)
            }
        }
    }
}

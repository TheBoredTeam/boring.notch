import Adhan
import Foundation
@testable import SakinaKit
import Testing

struct PrayerCalculatorTests {
    private let cairo = PrayerLocation(
        latitude: 30.0444, longitude: 31.2357,
        timeZoneID: "Africa/Cairo", countryCode: "EG", displayName: "Cairo"
    )
    private let istanbul = PrayerLocation(
        latitude: 41.0082, longitude: 28.9784,
        timeZoneID: "Europe/Istanbul", countryCode: "TR", displayName: "Istanbul"
    )
    private let makkah = PrayerLocation(
        latitude: 21.4225, longitude: 39.8262,
        timeZoneID: "Asia/Riyadh", countryCode: "SA", displayName: "Makkah"
    )
    private let winterDay = DateComponents(year: 2027, month: 1, day: 15)

    @Test(arguments: [
        ("EG", PrayerMethodPreset.egypt),
        ("SA", .saudi),
        ("KW", .kuwait),
        ("QA", .qatar),
        ("AE", .uae),
        ("JO", .jordan),
        ("DZ", .algeria),
        ("TR", .turkey),
        ("FR", .muslimWorldLeague),
        (nil, .muslimWorldLeague),
    ] as [(String?, PrayerMethodPreset)])
    func testCountryMapping(code: String?, expected: PrayerMethodPreset) {
        #expect(PrayerMethodPreset.forCountry(code) == expected)
    }

    @Test func testOffsetsShiftTimes() throws {
        let base = PrayerCalculator.times(on: winterDay, at: cairo, settings: PrayerSettings(preset: .egypt))
        let shifted = PrayerCalculator.times(
            on: winterDay, at: cairo,
            settings: PrayerSettings(preset: .egypt, offsetsMinutes: [.fajr: 2])
        )
        let baseFajr = try #require(base.times[.fajr])
        let shiftedFajr = try #require(shifted.times[.fajr])
        #expect(shiftedFajr.timeIntervalSince(baseFajr) == 120)
        let baseDhuhr = try #require(base.times[.dhuhr])
        #expect(shifted.times[.dhuhr] == baseDhuhr)
    }

    @Test func testOffsetsAddToPresetAdjustments() throws {
        let coordinates = Coordinates(latitude: cairo.latitude, longitude: cairo.longitude)
        var parameters = CalculationMethod.other.params
        parameters.fajrAngle = 18
        parameters.ishaAngle = 18
        parameters.highLatitudeRule = HighLatitudeRule.recommended(for: coordinates)
        let unadjusted = try #require(
            PrayerTimes(coordinates: coordinates, date: winterDay, calculationParameters: parameters)
        )
        let result = PrayerCalculator.times(
            on: winterDay, at: cairo,
            settings: PrayerSettings(preset: .jordan, offsetsMinutes: [.maghrib: 2])
        )
        let maghrib = try #require(result.times[.maghrib])
        #expect(maghrib.timeIntervalSince(unadjusted.maghrib) == 540)
    }

    @Test(arguments: [PrayerMethodPreset.saudi, .algeria], [
        DateComponents(year: 2027, month: 1, day: 15),
        DateComponents(year: 2027, month: 2, day: 20),
        DateComponents(year: 2027, month: 9, day: 10),
    ])
    func testOffsetsAndHanafiAsrWithUpwardRounding(preset: PrayerMethodPreset, day: DateComponents) throws {
        let offsets: [SakinaPrayer: Int] = [.fajr: -3, .sunrise: 2, .dhuhr: 1, .asr: 7, .maghrib: 4, .isha: -5]
        let base = PrayerCalculator.times(on: day, at: makkah, settings: PrayerSettings(preset: preset)).times
        let shifted = PrayerCalculator.times(
            on: day, at: makkah, settings: PrayerSettings(preset: preset, offsetsMinutes: offsets)
        ).times
        for (prayer, minutes) in offsets {
            let gap = try #require(shifted[prayer]).timeIntervalSince(#require(base[prayer]))
            #expect(gap == Double(minutes) * 60)
        }
        let hanafi = PrayerCalculator.times(
            on: day, at: makkah, settings: PrayerSettings(preset: preset, hanafiAsr: true)
        ).times
        #expect(try #require(hanafi[.asr]) > #require(base[.asr]))
        #expect(hanafi.filter { $0.key != .asr } == base.filter { $0.key != .asr })
    }

    @Test func testHanafiAsrIsLater() throws {
        let shafi = PrayerCalculator.times(on: winterDay, at: cairo, settings: PrayerSettings(preset: .egypt))
        let hanafi = PrayerCalculator.times(
            on: winterDay, at: cairo,
            settings: PrayerSettings(preset: .egypt, hanafiAsr: true)
        )
        let shafiAsr = try #require(shafi.times[.asr])
        let hanafiAsr = try #require(hanafi.times[.asr])
        #expect(hanafiAsr > shafiAsr)
    }

    @Test(arguments: PrayerMethodPreset.allCases)
    func testOrdering(preset: PrayerMethodPreset) throws {
        let day = DateComponents(year: 2027, month: 6, day: 21)
        let result = PrayerCalculator.times(on: day, at: istanbul, settings: PrayerSettings(preset: preset))
        let ordered = try SakinaPrayer.allCases.map { try #require(result.times[$0]) }
        #expect(zip(ordered, ordered.dropFirst()).allSatisfy { $0 < $1 })
        #expect(result.day == day)
    }

    @Test(arguments: [
        (30.0444, 31.2357, "Africa/Cairo"),
        (1.87, -157.43, "Pacific/Kiritimati"),
        (-13.83, -171.76, "Pacific/Apia"),
        (21.31, -157.86, "Pacific/Honolulu"),
    ])
    func testTimesFallOnRequestedLocalDay(latitude: Double, longitude: Double, timeZoneID: String) throws {
        let location = PrayerLocation(
            latitude: latitude, longitude: longitude,
            timeZoneID: timeZoneID, countryCode: nil, displayName: timeZoneID
        )
        let result = PrayerCalculator.times(on: winterDay, at: location, settings: PrayerSettings())
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: timeZoneID))
        #expect(result.times.count == SakinaPrayer.allCases.count)
        for date in result.times.values {
            #expect(calendar.component(.day, from: date) == 15)
        }
    }

    private func maghribToIsha(on day: DateComponents) throws -> TimeInterval {
        let result = PrayerCalculator.times(on: day, at: makkah, settings: PrayerSettings(preset: .saudi))
        let maghrib = try #require(result.times[.maghrib])
        let isha = try #require(result.times[.isha])
        return isha.timeIntervalSince(maghrib)
    }

    @Test func testUmmAlQuraRamadanIsha() throws {
        #expect(try maghribToIsha(on: DateComponents(year: 2025, month: 3, day: 5)) == 7200)
    }

    @Test func testUmmAlQuraOutsideRamadanIsha() throws {
        #expect(try maghribToIsha(on: DateComponents(year: 2025, month: 4, day: 5)) == 5400)
    }

    @Test func testRamadanAdjustmentOnlySaudi() throws {
        let day = DateComponents(year: 2025, month: 3, day: 5)
        let coordinates = Coordinates(latitude: cairo.latitude, longitude: cairo.longitude)
        var parameters = CalculationMethod.egyptian.params
        parameters.madhab = .shafi
        parameters.highLatitudeRule = HighLatitudeRule.recommended(for: coordinates)
        let expected = try #require(
            PrayerTimes(coordinates: coordinates, date: day, calculationParameters: parameters)
        )
        let result = PrayerCalculator.times(on: day, at: cairo, settings: PrayerSettings(preset: .egypt))
        #expect(result.times[.isha] == expected.isha)
    }

    @Test(arguments: 1...12)
    func testKuwaitUsesItsOwnAngles(month: Int) throws {
        let kuwaitCity = PrayerLocation(
            latitude: 29.3759, longitude: 47.9774,
            timeZoneID: "Asia/Kuwait", countryCode: "KW", displayName: "Kuwait City"
        )
        let day = DateComponents(year: 2027, month: month, day: 15)
        var parameters = CalculationMethod.other.params
        parameters.fajrAngle = 18
        parameters.ishaAngle = 17.5
        let expected = try #require(PrayerTimes(
            coordinates: Coordinates(latitude: kuwaitCity.latitude, longitude: kuwaitCity.longitude),
            date: day, calculationParameters: parameters
        ))
        let result = PrayerCalculator.times(
            on: day, at: kuwaitCity, settings: PrayerSettings(preset: .forCountry("KW"))
        )
        #expect(result.times == [
            .fajr: expected.fajr, .sunrise: expected.sunrise, .dhuhr: expected.dhuhr,
            .asr: expected.asr, .maghrib: expected.maghrib, .isha: expected.isha,
        ])
    }

    @Test(arguments: [PrayerMethodPreset.muslimWorldLeague, .turkey])
    func testSummerNightIsSplitInSeventhsAbove48Degrees(preset: PrayerMethodPreset) throws {
        let munich = PrayerLocation(
            latitude: 48.1351, longitude: 11.582,
            timeZoneID: "Europe/Berlin", countryCode: "DE", displayName: "Munich"
        )
        func times(onJuneDay day: Int) -> [SakinaPrayer: Date] {
            PrayerCalculator.times(
                on: DateComponents(year: 2027, month: 6, day: day), at: munich,
                settings: PrayerSettings(preset: preset)
            ).times
        }
        let today = times(onJuneDay: 21)
        let sunrise = try #require(today[.sunrise])
        let maghrib = try #require(today[.maghrib])
        let seventh = try #require(times(onJuneDay: 22)[.sunrise]).timeIntervalSince(maghrib) / 7
        let tolerance: TimeInterval = 600
        #expect(try abs(sunrise.timeIntervalSince(#require(today[.fajr])) - seventh) <= tolerance)
        #expect(try abs(#require(today[.isha]).timeIntervalSince(maghrib) - seventh) <= tolerance)
    }

    @Test(arguments: [(6, false), (7, true), (10, true), (11, false)])
    func testSaudiFajrRoundsUpOnlyInSeason(month: Int, roundsUp: Bool) {
        #expect(PrayerMethodPreset.saudi.fajrRounding(inMonth: month) == (roundsUp ? .up : .nearest))
    }
}

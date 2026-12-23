import SakinaKit
import Testing

struct NearestCityTests {
    private static func city(_ name: String, _ country: String, _ zone: String, _ lat: Double, _ lon: Double) -> PrayerLocation {
        PrayerLocation(latitude: lat, longitude: lon, timeZoneID: zone, countryCode: country, displayName: name)
    }

    private let cities = [
        city("Cairo", "EG", "Africa/Cairo", 30.0444, 31.2357),
        city("Suez", "EG", "Africa/Cairo", 29.9668, 32.5498),
        city("Aqaba", "JO", "Asia/Amman", 29.5321, 35.0063),
    ]

    private func fix(_ lat: Double, _ lon: Double, _ zone: String) -> PrayerLocation {
        PrayerLocation(latitude: lat, longitude: lon, timeZoneID: zone, countryCode: nil, displayName: "")
    }

    @Test func picksTheClosestCity() {
        #expect(fix(30.01, 31.21, "Africa/Cairo").nearest(in: cities, withinKilometers: 100)?.displayName == "Cairo")
        #expect(fix(29.9, 32.4, "Africa/Cairo").nearest(in: cities, withinKilometers: 100)?.displayName == "Suez")
    }

    @Test func doesNotCrossTheBorderFromTabaToAqaba() {
        let taba = fix(29.492, 34.897, "Africa/Cairo")
        #expect(taba.nearest(in: cities, withinKilometers: 100) == nil)
        #expect(taba.nearest(in: cities, withinKilometers: 500)?.countryCode == "EG")
    }

    @Test func findsNothingFarAwayOrInAnotherTimeZone() {
        #expect(fix(52.52, 13.405, "Africa/Cairo").nearest(in: cities, withinKilometers: 500) == nil)
        #expect(fix(30.01, 31.21, "Europe/Berlin").nearest(in: cities, withinKilometers: 500) == nil)
        #expect(fix(30.01, 31.21, "Africa/Cairo").nearest(in: [], withinKilometers: 500) == nil)
    }
}

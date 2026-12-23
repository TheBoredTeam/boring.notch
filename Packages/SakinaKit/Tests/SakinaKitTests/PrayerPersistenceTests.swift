import Foundation
import SakinaKit
import Testing

struct PrayerPersistenceTests {
    private func roundTrip<Value: Codable>(_ value: Value) throws -> Value {
        try JSONDecoder().decode(Value.self, from: JSONEncoder().encode(value))
    }

    @Test func settingsKeepPerPrayerOffsets() throws {
        let settings = PrayerSettings(
            preset: .egypt, hanafiAsr: true,
            offsetsMinutes: [.fajr: -30, .maghrib: 1, .isha: 30]
        )
        #expect(try roundTrip(settings) == settings)
    }

    @Test func locationKeepsAllFields() throws {
        let location = PrayerLocation(
            latitude: 30.0444, longitude: 31.2357,
            timeZoneID: "Africa/Cairo", countryCode: nil, displayName: "القاهرة"
        )
        #expect(try roundTrip(location) == location)
    }
}

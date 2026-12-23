import Foundation
import SakinaKit
import Testing

struct PrayerPreferencesTests {
    private let offsets: [SakinaPrayer: Int] = [.fajr: 2, .maghrib: -1]

    private func decode(_ json: String) throws -> PrayerPreferences {
        try JSONDecoder().decode(PrayerPreferences.self, from: Data(json.utf8))
    }

    @Test func methodFollowsTheCountry() {
        let preferences = PrayerPreferences()
        let presets = ["EG", "TR", "SA"].map { preferences.settings(forCountry: $0).preset }
        #expect(presets == [.egypt, .turkey, .saudi])
    }

    @Test(arguments: ["FR", nil] as [String?])
    func unknownCountryUsesMuslimWorldLeague(country: String?) {
        #expect(PrayerPreferences().settings(forCountry: country).preset == .muslimWorldLeague)
    }

    @Test(arguments: ["EG", "TR", "SA", nil] as [String?])
    func chosenMethodStaysInEveryCountry(country: String?) {
        let preferences = PrayerPreferences(chosenPreset: .kuwait)
        #expect(preferences.settings(forCountry: country).preset == .kuwait)
    }

    @Test func hanafiAndOffsetsDoNotLockTheMethod() {
        var preferences = PrayerPreferences()
        preferences.hanafiAsr = true
        preferences.offsetsMinutes = offsets
        #expect(
            preferences.settings(forCountry: "EG")
                == PrayerSettings(preset: .egypt, hanafiAsr: true, offsetsMinutes: offsets)
        )
        #expect(
            preferences.settings(forCountry: "TR")
                == PrayerSettings(preset: .turkey, hanafiAsr: true, offsetsMinutes: offsets)
        )
    }

    @Test func automaticMethodReturnsAfterAChoiceIsCleared() {
        var preferences = PrayerPreferences(chosenPreset: .kuwait)
        preferences.chosenPreset = nil
        #expect(preferences.settings(forCountry: "SA").preset == .saudi)
    }

    @Test(arguments: [nil, .jordan] as [PrayerMethodPreset?])
    func keepsAllFieldsWhenStored(chosenPreset: PrayerMethodPreset?) throws {
        let preferences = PrayerPreferences(chosenPreset: chosenPreset, hanafiAsr: true, offsetsMinutes: offsets)
        let stored = try JSONEncoder().encode(preferences)
        #expect(try JSONDecoder().decode(PrayerPreferences.self, from: stored) == preferences)
    }

    @Test func oldStoredSettingsKeepOffsetsAndBecomeAutomatic() throws {
        let preferences = try decode(
            #"{"hanafiAsr":true,"offsetsMinutes":["fajr",2,"maghrib",-1],"preset":"egypt"}"#
        )
        #expect(preferences == PrayerPreferences(hanafiAsr: true, offsetsMinutes: offsets))
    }

    @Test func unknownStoredMethodKeepsOffsets() throws {
        let preferences = try decode(
            #"{"chosenPreset":"removed","hanafiAsr":true,"offsetsMinutes":["fajr",2,"maghrib",-1]}"#
        )
        #expect(preferences == PrayerPreferences(hanafiAsr: true, offsetsMinutes: offsets))
    }

    @Test func countryChangeMovesTheNextAlert() throws {
        var istanbul = PrayerLocation(
            latitude: 41.0082, longitude: 28.9784,
            timeZoneID: "Europe/Istanbul", countryCode: "EG", displayName: "Istanbul"
        )
        let preferences = PrayerPreferences()
        func scheduler() -> PrayerScheduler {
            PrayerScheduler(
                location: istanbul, settings: preferences.settings(forCountry: istanbul.countryCode)
            )
        }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: istanbul.timeZoneID))
        let afternoon = try #require(calendar.date(from: DateComponents(year: 2027, month: 1, day: 15, hour: 17)))

        var planner = PrayerAlertPlanner(scheduler: scheduler(), now: afternoon)
        let egyptian = try #require(planner.nextFireDate(after: afternoon))
        istanbul.countryCode = "TR"
        #expect(planner.reschedule(scheduler(), at: afternoon).isEmpty)
        let turkish = try #require(planner.nextFireDate(after: afternoon))
        #expect(turkish.timeIntervalSince(egyptian) >= 300)
    }
}

import SakinaKit
import Testing

struct LocationLookupTests {
    private let cairo = PrayerLocation(
        latitude: 30.0444, longitude: 31.2357,
        timeZoneID: "Africa/Cairo", countryCode: "EG", displayName: "Cairo"
    )
    private let istanbul = PrayerLocation(
        latitude: 41.0082, longitude: 28.9784,
        timeZoneID: "Europe/Istanbul", countryCode: "TR", displayName: "Istanbul"
    )

    private func unnamed(_ location: PrayerLocation, movedNorth degrees: Double = 0) -> PrayerLocation {
        PrayerLocation(
            latitude: location.latitude + degrees, longitude: location.longitude,
            timeZoneID: location.timeZoneID, countryCode: nil, displayName: "30.04, 31.24"
        )
    }

    @Test func looksUpTheFirstFix() {
        #expect(LocationLookup().isNeeded(for: unnamed(cairo)))
    }

    @Test func doesNotRepeatASuccessfulLookupNearby() {
        var lookup = LocationLookup()
        #expect(lookup.resolve(cairo, nameFound: true, stored: nil) == cairo)
        #expect(!lookup.isNeeded(for: unnamed(cairo, movedNorth: 0.02)))
        #expect(lookup.isNeeded(for: unnamed(cairo, movedNorth: 0.1)))
        #expect(lookup.isNeeded(for: unnamed(istanbul)))
    }

    @Test func retriesAFailedLookupInTheSamePlace() {
        var lookup = LocationLookup()
        #expect(lookup.resolve(unnamed(cairo), nameFound: false, stored: nil) == unnamed(cairo))
        #expect(lookup.isNeeded(for: unnamed(cairo)))
    }

    @Test func failedLookupKeepsTheStoredNameAndCountryNearby() {
        var lookup = LocationLookup()
        let nearby = unnamed(cairo, movedNorth: 0.02)
        #expect(lookup.resolve(nearby, nameFound: false, stored: cairo) == cairo)
        #expect(lookup.isNeeded(for: nearby))
    }

    @Test func failedLookupFarAwayDoesNotKeepTheStoredCity() {
        var lookup = LocationLookup()
        #expect(lookup.resolve(unnamed(istanbul), nameFound: false, stored: cairo) == unnamed(istanbul))
    }

    @Test func looksUpAgainAfterReturningFromAFailedLookup() {
        var lookup = LocationLookup()
        _ = lookup.resolve(cairo, nameFound: true, stored: nil)
        _ = lookup.resolve(unnamed(istanbul), nameFound: false, stored: cairo)
        #expect(lookup.isNeeded(for: unnamed(cairo)))
    }

    @Test func secondFailureUsesTheNewTimeZone() {
        var lookup = LocationLookup()
        var fix = unnamed(istanbul)
        fix.timeZoneID = "Africa/Cairo"
        let stored = lookup.resolve(fix, nameFound: false, stored: nil)
        fix.timeZoneID = "Europe/Istanbul"
        #expect(lookup.resolve(fix, nameFound: false, stored: stored) == fix)
    }
}

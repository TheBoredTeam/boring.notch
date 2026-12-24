import Defaults
import Foundation
import SakinaKit

struct PrayerConfiguration: Equatable {
    let location: PrayerLocation
    let settings: PrayerSettings

    @MainActor static var current: PrayerConfiguration? {
        guard let location = PrayerLocationProvider.shared.location else { return nil }
        return PrayerConfiguration(
            location: location,
            settings: Defaults[.prayerPreferences].settings(forCountry: location.countryCode)
        )
    }

    var timeZone: TimeZone {
        TimeZone(identifier: location.timeZoneID) ?? .current
    }

    var scheduler: PrayerScheduler {
        PrayerScheduler(location: location, settings: settings)
    }

    var timeText: PrayerTimeText {
        PrayerTimeText(language: CityCatalog.language, region: .current, timeZone: timeZone)
    }
}

@MainActor
enum PrayerServices {
    static func start() {
        PrayerLocationProvider.shared.start()
        AdhanController.shared.start()
        DhikrReminder.shared.start()
    }
}

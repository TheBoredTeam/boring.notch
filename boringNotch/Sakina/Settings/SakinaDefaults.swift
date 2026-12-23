import Defaults
import SakinaKit

extension PrayerPreferences: @retroactive Defaults.Serializable {}
extension PrayerLocation: @retroactive Defaults.Serializable {}
extension PrayerAlertMode: @retroactive Defaults.Serializable {}
extension AdhanRecording: Defaults.Serializable {}

extension Defaults.Keys {
    static let prayerPreferences = Key<PrayerPreferences>("prayerSettings", default: PrayerPreferences())
    static let prayerLocation = Key<PrayerLocation?>("prayerLocation")
    static let lastAutomaticLocation = Key<PrayerLocation?>("lastAutomaticLocation")
    static let useAutomaticLocation = Key<Bool>("useAutomaticLocation", default: true)
    static let hijriDayOffset = Key<Int>("hijriDayOffset", default: 0)
    static let adhanVolume = Key<Double>("adhanVolume", default: 1)
    static let fajrRecording = Key<AdhanRecording>("fajrRecording", default: .ahmedBukhari)

    static func prayerAlertMode(for prayer: SakinaPrayer) -> Key<PrayerAlertMode> {
        Key("prayerAlertMode-\(prayer.rawValue)", default: .adhan)
    }
}

import Defaults
import SakinaKit

extension PrayerPreferences: @retroactive Defaults.Serializable {}
extension PrayerLocation: @retroactive Defaults.Serializable {}
extension PrayerAlertMode: @retroactive Defaults.Serializable {}
extension AdhanVoice: Defaults.Serializable {}
extension TasbeehTarget: @retroactive Defaults.Serializable {}
extension ReminderSchedule: @retroactive Defaults.Serializable {}

extension Defaults.Keys {
    static let prayerPreferences = Key<PrayerPreferences>("prayerSettings", default: PrayerPreferences())
    static let prayerLocation = Key<PrayerLocation?>("prayerLocation")
    static let lastAutomaticLocation = Key<PrayerLocation?>("lastAutomaticLocation")
    static let useAutomaticLocation = Key<Bool>("useAutomaticLocation", default: true)
    static let hijriDayOffset = Key<Int>("hijriDayOffset", default: 0)
    static let adhanVolume = Key<Double>("adhanVolume", default: 1)
    static let adhanVoice = Key<AdhanVoice>("adhanVoice", default: .ahmedBukhari)
    static let worshipPage = Key<WorshipPage>("worshipPage", default: .times)
    static let showsSunnah = Key<Bool>("showsSunnah", default: true)
    static let quranDailyPages = Key<Int>("quranDailyPages", default: 4)
    static let quranCurrentPage = Key<Int>("quranCurrentPage", default: 1)
    static let tasbeehPhrase = Key<String>("tasbeehPhrase", default: AdhkarLibrary.tasbeehPhrases[0])
    static let tasbeehTarget = Key<TasbeehTarget>("tasbeehTarget", default: .thirtyThree)
    static let lastSurah = Key<Int>("lastSurah", default: 1)
    static let defaultReciter = Key<Reciter.ID>("defaultReciter", default: "mahmoud-husary/r1")
    static let showsVerses = Key<Bool>("showsVerses", default: true)
    static let dhikrReminder = Key<ReminderSchedule>("dhikrReminder", default: ReminderSchedule())

    static func prayerAlertMode(for prayer: SakinaPrayer) -> Key<PrayerAlertMode> {
        Key("prayerAlertMode-\(prayer.rawValue)", default: .adhan)
    }
}

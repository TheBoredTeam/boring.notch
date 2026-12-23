public struct PrayerPreferences: Codable, Equatable, Sendable {
    public var chosenPreset: PrayerMethodPreset?
    public var hanafiAsr: Bool
    public var offsetsMinutes: [SakinaPrayer: Int]

    public init(
        chosenPreset: PrayerMethodPreset? = nil,
        hanafiAsr: Bool = false,
        offsetsMinutes: [SakinaPrayer: Int] = [:]
    ) {
        self.chosenPreset = chosenPreset
        self.hanafiAsr = hanafiAsr
        self.offsetsMinutes = offsetsMinutes
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        chosenPreset = try? values.decode(PrayerMethodPreset.self, forKey: .chosenPreset)
        hanafiAsr = try values.decode(Bool.self, forKey: .hanafiAsr)
        offsetsMinutes = try values.decode([SakinaPrayer: Int].self, forKey: .offsetsMinutes)
    }

    public func settings(forCountry isoCode: String?) -> PrayerSettings {
        PrayerSettings(
            preset: chosenPreset ?? .forCountry(isoCode),
            hanafiAsr: hanafiAsr,
            offsetsMinutes: offsetsMinutes
        )
    }
}

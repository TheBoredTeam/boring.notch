public struct LocationLookup: Sendable {
    private static let samePlaceKilometers = 5.0

    private var named: PrayerLocation?
    private var storedIsNamed = true

    public init() {}

    public func isNeeded(for fix: PrayerLocation) -> Bool {
        guard let named else { return true }
        return named.kilometers(to: fix) > Self.samePlaceKilometers
    }

    public mutating func resolve(
        _ fix: PrayerLocation,
        nameFound: Bool,
        stored: PrayerLocation?
    ) -> PrayerLocation {
        named = nameFound ? fix : nil
        if !nameFound, storedIsNamed, let stored, stored.kilometers(to: fix) <= Self.samePlaceKilometers {
            return stored
        }
        storedIsNamed = nameFound
        return fix
    }
}

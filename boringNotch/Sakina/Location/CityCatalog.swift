import Foundation
import SakinaKit
import SwiftUI

struct City: Decodable, Identifiable, Hashable {
    let nameEn: String
    let nameAr: String
    let country: String
    let lat: Double
    let lon: Double
    let tz: String

    private enum CodingKeys: String, CodingKey {
        case nameEn = "name_en"
        case nameAr = "name_ar"
        case country, lat, lon, tz
    }

    var id: String { "\(country)/\(nameEn)" }

    var localizedName: String {
        CityCatalog.language.hasPrefix("ar") ? nameAr : nameEn
    }

    var countryName: String {
        CityCatalog.countryName(for: country)
    }

    var location: PrayerLocation {
        PrayerLocation(
            latitude: lat,
            longitude: lon,
            timeZoneID: tz,
            countryCode: country,
            displayName: localizedName
        )
    }
}

enum CityCatalog {
    static let cities: [City] = load()

    static var language: String {
        Bundle.main.preferredLocalizations.first ?? "en"
    }

    static var layoutDirection: LayoutDirection {
        Locale.Language(identifier: language).characterDirection == .rightToLeft ? .rightToLeft : .leftToRight
    }

    static func countryName(for code: String) -> String {
        if code == "PS" {
            return String(localized: "Palestine")
        }
        return Locale(identifier: language).localizedString(forRegionCode: code) ?? code
    }

    static func search(_ query: String) -> [City] {
        let needle = SearchFolding.fold(query.trimmingCharacters(in: .whitespaces))
        let matches = needle.isEmpty ? cities : cities.filter { city in
            [city.nameEn, city.nameAr, city.countryName].contains { SearchFolding.fold($0).contains(needle) }
        }
        return matches.sorted {
            ($0.countryName, $0.localizedName) < ($1.countryName, $1.localizedName)
        }
    }

    static func matching(_ location: PrayerLocation) -> City? {
        cities.first { $0.lat == location.latitude && $0.lon == location.longitude }
    }

    static func name(for location: PrayerLocation) -> String {
        let city = matching(location) ?? cities.first {
            $0.country == location.countryCode && [$0.nameEn, $0.nameAr].contains(location.displayName)
        }
        return city?.localizedName ?? location.displayName
    }

    private static func load() -> [City] {
        guard let url = Bundle.main.url(forResource: "cities", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let cities = try? JSONDecoder().decode([City].self, from: data)
        else {
            assertionFailure("cities.json is missing or invalid")
            return []
        }
        return cities.filter { TimeZone(identifier: $0.tz) != nil }
    }
}

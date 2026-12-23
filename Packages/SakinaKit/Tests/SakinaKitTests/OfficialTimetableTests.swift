import Foundation
import SakinaKit
import Testing

struct OfficialTimetableTests {
    private struct Entry: Decodable {
        let city: String
        let lat: Double
        let lon: Double
        let tz: String
        let country: String
        let date: String
        let times: [String: String]
    }

    private struct SampleTable: Decodable {
        let city: String
        let lat: Double
        let lon: Double
        let tz: String
        let country: String
        let rows: [String]
    }

    private static let unvalidatedCountries: Set<String> = ["KW"]

    private func fixture<T: Decodable>(_ name: String) throws -> T {
        let url = try #require(Bundle.module.url(
            forResource: name, withExtension: "json", subdirectory: "Fixtures"
        ))
        return try JSONDecoder().decode(T.self, from: Data(contentsOf: url))
    }

    private func fixtures() throws -> [Entry] {
        try fixture("official-timetables")
    }

    private func ummAlQuraSample(_ city: String) throws -> [Entry] {
        let tables: [SampleTable] = try fixture("umm-al-qura-sample-2027")
        let table = try #require(tables.first { $0.city == city })
        return try table.rows.map { row in
            let columns = row.split(separator: " ").map(String.init)
            try #require(columns.count == 7)
            return Entry(
                city: table.city, lat: table.lat, lon: table.lon, tz: table.tz, country: table.country,
                date: columns[0],
                times: Dictionary(uniqueKeysWithValues: zip(SakinaPrayer.allCases.map(\.rawValue), columns.dropFirst()))
            )
        }
    }

    private func formatter(for entry: Entry) throws -> DateFormatter {
        let timeZone = try #require(TimeZone(identifier: entry.tz))
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timeZone
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        return formatter
    }

    private func officialTime(_ prayer: SakinaPrayer, in entry: Entry) throws -> Date {
        let clock = try #require(entry.times[prayer.rawValue])
        return try #require(try formatter(for: entry).date(from: "\(entry.date) \(clock)"))
    }

    private func ourTimes(for entry: Entry) throws -> [SakinaPrayer: Date] {
        let location = PrayerLocation(
            latitude: entry.lat, longitude: entry.lon,
            timeZoneID: entry.tz, countryCode: entry.country, displayName: entry.city
        )
        let parts = entry.date.split(separator: "-").compactMap { Int($0) }
        try #require(parts.count == 3)
        let day = DateComponents(year: parts[0], month: parts[1], day: parts[2])
        return PrayerCalculator.times(
            on: day, at: location, settings: PrayerSettings(preset: .forCountry(entry.country))
        ).times
    }

    private func delta(_ prayer: SakinaPrayer, in entry: Entry) throws -> TimeInterval {
        try #require(try ourTimes(for: entry)[prayer]).timeIntervalSince(officialTime(prayer, in: entry))
    }

    private func expectWithinTolerance(_ entry: Entry) throws {
        let formatter = try formatter(for: entry)
        let result = try ourTimes(for: entry)
        for prayer in SakinaPrayer.allCases {
            let official = try officialTime(prayer, in: entry)
            let ours = try #require(result[prayer])
            let delta = ours.timeIntervalSince(official)
            #expect(
                abs(delta) <= 60,
                "\(entry.city) \(entry.date) \(prayer.rawValue): ours \(formatter.string(from: ours).suffix(5)), official \(formatter.string(from: official).suffix(5)), delta \(Int(delta)) s"
            )
        }
    }

    @Test func testFixturesCoverEveryValidatedCountry() throws {
        let covered = Set(try fixtures().map(\.country))
        #expect(covered == Set(["EG", "SA", "KW", "QA", "AE", "JO", "DZ", "TR"]).subtracting(Self.unvalidatedCountries))
    }

    @Test func testMatchesOfficialTimetables() throws {
        for entry in try fixtures() {
            try expectWithinTolerance(entry)
        }
    }

    @Test(arguments: [("Makkah", 14), ("Arar", 2)])
    func testMatchesUmmAlQuraSampleDays(city: String, days: Int) throws {
        let entries = try ummAlQuraSample(city)
        #expect(Set(entries.map(\.date)).count == days)
        for entry in entries {
            try expectWithinTolerance(entry)
        }
    }

    @Test func testMakkahRamadanSampleNeverExtendsOrCutsTheFast() throws {
        let ramadan = try ummAlQuraSample("Makkah").filter {
            try officialTime(.isha, in: $0).timeIntervalSince(officialTime(.maghrib, in: $0)) == 7200
        }
        #expect(ramadan.count == 4)
        for entry in ramadan {
            #expect(try delta(.fajr, in: entry) <= 0, "\(entry.city) \(entry.date) fajr is late")
            #expect(try delta(.maghrib, in: entry) >= 0, "\(entry.city) \(entry.date) maghrib is early")
        }
    }

    @Test(arguments: ["2027-03-09", "2027-04-07", "2027-05-11"])
    func testMakkahSpringFajrIsNotLate(date: String) throws {
        let entry = try #require(try ummAlQuraSample("Makkah").first { $0.date == date })
        #expect(try delta(.fajr, in: entry) <= 0, "\(entry.city) \(entry.date) fajr is late")
    }

    @Test func testAlgiersSampleFajrIsNeverLate() throws {
        for entry in try fixtures() where entry.country == "DZ" {
            #expect(try delta(.fajr, in: entry) <= 0, "\(entry.city) \(entry.date) fajr is late")
        }
    }
}

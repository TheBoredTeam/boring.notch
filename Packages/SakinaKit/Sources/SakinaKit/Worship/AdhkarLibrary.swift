import Foundation

public struct LocalizedPair: Codable, Equatable, Sendable {
    public let ar: String
    public let en: String

    public init(ar: String, en: String) {
        self.ar = ar
        self.en = en
    }

    public func text(in language: String) -> String {
        language.hasPrefix("ar") ? ar : en
    }
}

public struct DhikrStep: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let text: String
    public let count: Int
    public let source: LocalizedPair?
    public let onlyAfter: [SakinaPrayer]?

    public init(
        id: String,
        text: String,
        count: Int,
        source: LocalizedPair? = nil,
        onlyAfter: [SakinaPrayer]? = nil
    ) {
        self.id = id
        self.text = text
        self.count = count
        self.source = source
        self.onlyAfter = onlyAfter
    }

    public var isLong: Bool {
        let letters = text.unicodeScalars.count {
            switch $0.properties.generalCategory {
            case .uppercaseLetter, .lowercaseLetter, .titlecaseLetter, .otherLetter: true
            default: false
            }
        }
        return letters > 180
    }
}

public enum AdhkarLibrary {
    private struct Content: Decodable {
        let sets: [String: [DhikrStep]]
        let reminders: [String]
        let tasbeeh: [String]
    }

    private static let content: Content = bundledContent("adhkar")

    public static let reminderPhrases: [DhikrStep] = {
        let steps = content.sets.values.joined()
        return content.reminders.compactMap { id in steps.first { $0.id == id } }
    }()

    public static let tasbeehPhrases: [String] = content.tasbeeh

    public static func steps(in set: AdhkarSetID, after prayer: SakinaPrayer?) -> [DhikrStep] {
        (content.sets[set.rawValue] ?? []).filter { step in
            guard let onlyAfter = step.onlyAfter else { return true }
            guard let prayer else { return false }
            return onlyAfter.contains(prayer)
        }
    }
}

public struct QuranPages: Sendable {
    private struct Content: Decodable {
        let surahs: [LocalizedPair]
        let pages: [Int]
    }

    private static let content: Content = bundledContent("quran-pages")

    public static let count = 604

    public static var surahNames: [LocalizedPair] { content.surahs }

    public static func surah(onPage page: Int) -> (number: Int, name: LocalizedPair) {
        let number = content.pages[min(max(page, 1), count) - 1]
        return (number, content.surahs[number - 1])
    }
}

func bundledJSON(_ name: String) throws -> Data {
    guard let url = Bundle.module.url(forResource: name, withExtension: "json") else {
        fatalError("\(name).json is missing from the SakinaKit bundle")
    }
    return try Data(contentsOf: url)
}

func bundledContent<Content: Decodable>(_ name: String) -> Content {
    do {
        return try JSONDecoder().decode(Content.self, from: bundledJSON(name))
    } catch {
        fatalError("\(name).json cannot be read: \(error)")
    }
}

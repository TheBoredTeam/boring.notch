public struct QuranTextGuard: Sendable {
    private struct Position: Sendable {
        let surah: Int
        let word: Int
    }

    private static let shortestQuote = 4

    private let ids: [String: Int]
    private let surahs: [[Int]]
    private let starts: [[Int]: [Position]]

    public init(text: QuranText) {
        var ids: [String: Int] = [:]
        let surahs = text.surahs.map { verses in
            verses.flatMap(Self.words).map { word in
                let id = ids[word] ?? ids.count
                ids[word] = id
                return id
            }
        }
        var starts: [[Int]: [Position]] = [:]
        for (surah, words) in surahs.enumerated() {
            for word in words.indices.dropLast(Self.shortestQuote - 1) {
                let opening = Array(words[word..<word + Self.shortestQuote])
                starts[opening, default: []].append(Position(surah: surah, word: word))
            }
        }
        self.ids = ids
        self.surahs = surahs
        self.starts = starts
    }

    public func containsQuran(_ lines: [String]) -> Bool {
        lines.contains(where: isQuote)
    }

    private func isQuote(_ line: String) -> Bool {
        let words = Self.words(line)
        let quote = words.compactMap { ids[$0] }
        guard quote.count == words.count, quote.count >= Self.shortestQuote else { return false }
        return starts[Array(quote.prefix(Self.shortestQuote)), default: []].contains {
            surahs[$0.surah][$0.word...].starts(with: quote)
        }
    }

    private static func words(_ text: String) -> [String] {
        SearchFolding.fold(text).unicodeScalars
            .split(whereSeparator: \.properties.isWhitespace)
            .map { String(String.UnicodeScalarView($0.filter(isComparedLetter))) }
            .filter { !$0.isEmpty }
    }

    private static func isComparedLetter(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar {
        case "\u{0621}", "\u{0627}": false
        default:
            switch scalar.properties.generalCategory {
            case .uppercaseLetter, .lowercaseLetter, .titlecaseLetter, .otherLetter: true
            default: false
            }
        }
    }
}

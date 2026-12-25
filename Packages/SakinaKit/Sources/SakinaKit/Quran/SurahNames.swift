import Foundation

struct SurahNames: Sendable {
    private static let longestName = 3
    private static let articles: Set<String> = [
        "al", "el", "il", "ul", "an", "en", "un", "ar", "er", "ur", "as", "es", "us", "ash", "ach", "ech", "ush",
        "at", "et", "ut", "ath", "az", "ez", "uz", "ad", "ed", "ud", "adh", "e", "i", "ال",
    ]
    private static let kahfOrQaf: Set<String> = ["kaf", "kaaf"]
    private static let kahfWithArticle: Set<String> = ["alkaf", "elkaf", "alkaaf"]
    private static let unclear = "?"
    private static let otherNames: [Int: [String]] = [
        3: ["Imran"],
        9: ["Baraah", "براءة"],
        17: ["Bani Israil", "بني إسرائيل"],
        20: ["Toha"],
        21: ["Enbiya"],
        35: ["Malaika", "الملائكة"],
        36: ["Yasin", "ياسين"],
        38: ["صاد"],
        40: ["Mumin", "المؤمن"],
        41: ["Ha Mim Sajda", "حم السجدة"],
        48: ["Fateh", "Fat-h", "Fetih"],
        50: ["قاف"],
        51: ["Zariyat"],
        68: ["Nun", "ن", "نون"],
        76: ["Dahr", "الدهر"],
        78: ["Nebe", "Amma", "عم"],
        94: ["Inshirah", "الانشراح", "Alam Nashrah", "Sharah"],
        96: ["Iqra", "اقرأ"],
        99: ["Zilzal", "الزلزال"],
        103: ["Ashr"],
        108: ["Kausar"],
        110: ["Nashr"],
        111: ["Lahab", "اللهب"],
        112: ["Ihlas"],
    ]
    private static let letters = [
        ("sh", "š"), ("ch", "š"), ("kh", "x"), ("gh", "g"), ("dh", "d"), ("th", "t"), ("dj", "j"),
        ("sy", "š"), ("ts", "t"), ("dz", "d"), ("c", "j"), ("q", "k"),
        ("v", "u"), ("w", "u"), ("o", "u"), ("y", "i"), ("e", "i"),
    ]

    private var spellings: [String: Set<Int>] = [:]
    private var consonants: [String: Set<Int>] = [:]

    init() {
        for (index, name) in QuranPages.surahNames.enumerated() {
            add([name.ar, name.en], of: index + 1)
        }
        let official = consonants
        for (surah, names) in Self.otherNames { add(names, of: surah) }
        consonants = consonants.filter { official[$0.key].map($0.value.isSubset) ?? true }
    }

    private mutating func add(_ names: [String], of surah: Int) {
        for name in names {
            let words = Self.withoutArticles(TrackWords.parts(of: name).joined())
            spellings[Self.spelling(of: words), default: []].insert(surah)
            consonants[Self.consonants(of: words), default: []].insert(surah)
        }
    }

    func surahs(named words: [String]) -> Set<Int> {
        let readings = Self.readings(of: words)
        return Self.first(of: readings.map(Self.spelling), in: spellings)
            ?? Self.first(of: readings.map(Self.consonants).filter { $0.count > 1 }, in: consonants)
            ?? []
    }

    func surahs(spelled words: [String]) -> Set<Int> {
        Self.first(of: Self.readings(of: words).map(Self.spelling), in: spellings) ?? []
    }

    func surahs(startingWith words: ArraySlice<String>) -> Set<Int> {
        longest(Self.withoutArticles(words).prefix(Self.longestName)) { $0.prefix($1) }
    }

    func surahs(endingWith words: ArraySlice<String>) -> Set<Int> {
        longest(Self.withoutArticles(words).suffix(Self.longestName)) { $0.suffix($1) }
    }

    private func longest(
        _ words: ArraySlice<String>, _ cut: (ArraySlice<String>, Int) -> ArraySlice<String>
    ) -> Set<Int> {
        let names = stride(from: words.count, to: 0, by: -1).map { Array(cut(words, $0)) }
        return names.lazy.map(surahs(spelled:)).first { !$0.isEmpty }
            ?? names.lazy.map(surahs(named:)).first { !$0.isEmpty }
            ?? []
    }

    private static func first(of keys: [String], in table: [String: Set<Int>]) -> Set<Int>? {
        keys.lazy.compactMap { table[$0] }.first
    }

    private static func withoutArticles(_ words: some Sequence<String>) -> [String] {
        var kept: [String] = []
        var previous = ""
        for word in words {
            defer { previous = word }
            if kahfOrQaf.contains(word) {
                kept.append(["al", "el"].contains(previous) ? "kahf" : unclear)
            } else if kahfWithArticle.contains(word) {
                kept.append("kahf")
            } else if !articles.contains(word) {
                kept.append(word)
            }
        }
        return kept
    }

    private static func readings(of words: [String]) -> [[String]] {
        let words = withoutArticles(words)
        guard let first = words.first else { return [] }
        return [words] + withoutJoinedArticle(first).map { [$0] + words.dropFirst() }
    }

    private static func withoutJoinedArticle(_ word: String) -> [String] {
        guard word.count > 4, let vowel = word.first, "ae".contains(vowel) else { return [] }
        let rest = word.dropFirst()
        if rest.hasPrefix("l") { return [String(rest.dropFirst())] }
        for sound in ["sh", "sy", "th", "dh"] where rest.hasPrefix(sound + sound) {
            return [String(rest.dropFirst(2))]
        }
        return rest.first == rest.dropFirst().first ? [String(rest.dropFirst())] : []
    }

    private static func spelling(of words: [String]) -> String {
        withoutDoubles(words.map(sounds).joined())
    }

    private static func consonants(of words: [String]) -> String {
        let spelling = spelling(of: words)
        guard let first = words.first?.first else { return "" }
        let kept = "yw".contains(first) ? 1 : 0
        return spelling.prefix(kept) + spelling.dropFirst(kept).filter { !"aiu".contains($0) }
    }

    private static func sounds(of word: String) -> String {
        if word.hasPrefix("ال") {
            return word.count > 3 ? String(word.dropFirst(2)) : word
        }
        let word = word.hasSuffix("ah") && word != "allah" ? String(word.dropLast()) : word
        return letters.reduce(word) { $0.replacingOccurrences(of: $1.0, with: $1.1) }
    }

    private static func withoutDoubles(_ text: String) -> String {
        text.reduce(into: "") { if $0.last != $1 { $0.append($1) } }
    }
}

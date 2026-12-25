struct ReciterNames: Sendable {
    private static let titles: Set<String> = [
        "sheikh", "shaikh", "sheik", "shaik", "shaykh", "sheykh", "shekh", "cheikh", "qari", "qaree", "kari", "imam",
        "dr", "شيخ", "الشيخ", "القاري", "قاري", "الامام", "الدكتور",
        "quran", "topic", "official", "القران", "الكريم",
    ]
    private static let articles: Set<String> = ["al", "el", "ash", "as"]

    private let owners: [String: Reciter.ID]
    private let nameWords: [Reciter.ID: Set<String>]
    private let longestAlias: Int

    init(_ reciters: [Reciter]) {
        var owners: [String: Reciter.ID] = [:]
        var nameWords: [Reciter.ID: Set<String>] = [:]
        for reciter in reciters {
            for alias in reciter.aliases {
                let words = Self.withoutTitles(TrackWords.parts(of: alias).joined())
                owners[words.joined()] = reciter.id
                nameWords[reciter.id, default: []].formUnion(words.filter { !Self.articles.contains($0) })
            }
        }
        self.owners = owners
        self.nameWords = nameWords
        longestAlias = owners.keys.map(\.count).max() ?? 0
    }

    func reciter(named words: [String]) -> Reciter.ID? {
        owners[Self.withoutTitles(words).joined()]
    }

    func words(of reciter: Reciter.ID) -> Set<String> {
        nameWords[reciter, default: []]
    }

    func mentioned(in words: [String], withSurnames: Bool = true) -> Set<Reciter.ID> {
        let words = Self.withoutTitles(words)
        return words.indices.reduce(into: []) { found, start in
            for (range, owner) in names(in: words, from: start)
                where withSurnames || words[range].count(where: { !Self.articles.contains($0) }) > 1 {
                found.insert(owner)
            }
        }
    }

    func withoutNames(_ words: [String]) -> [String] {
        let words = Self.withoutTitles(words)
        var kept: [String] = []
        var index = 0
        while index < words.count {
            if let name = names(in: words, from: index).last {
                index = name.range.upperBound
            } else {
                kept.append(words[index])
                index += 1
            }
        }
        return kept
    }

    private func names(in words: [String], from start: Int) -> [(range: Range<Int>, owner: Reciter.ID)] {
        var found: [(Range<Int>, Reciter.ID)] = []
        var name = ""
        for index in start..<words.count {
            name += words[index]
            guard name.count <= longestAlias + 1 else { break }
            let owner = owners[name] ?? (name.hasPrefix("و") ? owners[String(name.dropFirst())] : nil)
            if let owner { found.append((start..<index + 1, owner)) }
        }
        return found
    }

    private static func withoutTitles(_ words: some Collection<String>) -> [String] {
        let words = Array(words)
        return words.indices.filter { index in
            if titles.contains(words[index]) { return false }
            let next = index + 1
            return !(articles.contains(words[index]) && next < words.count && titles.contains(words[next]))
        }.map { words[$0] }
    }
}

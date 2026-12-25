import Foundation

public struct TrackInfo: Hashable, Sendable {
    public var title, artist, album: String
    public var length: TimeInterval

    public init(title: String, artist: String, album: String, length: TimeInterval) {
        self.title = title
        self.artist = artist
        self.album = album
        self.length = length
    }
}

public enum TrackKind: Equatable, Sendable {
    case song, unknownRecitation, recitation(reciter: Reciter.ID, surah: Int)
}

public struct RecitationMatcher: Sendable {
    private static let surahWords: Set<String> = [
        "surah", "surath", "soorah", "soora", "soorat", "sourate", "sourat", "sourah",
        "suratul", "suratun", "suratur", "suratus", "suratush", "suratut", "suratuz", "suratud",
        "suresi", "surasi", "سوره", "السوره", "سورت",
    ]
    private static let ambiguousSurahWords: Set<String> = ["sura", "surat", "surate", "sorah", "sorat", "soura"]
    private static let surahWordsAfterTheName: Set<String> = ["suresi", "surasi"]
    private static let germanSurahWord = "sure"
    private static let quranWords: Set<String> = [
        "quran", "alquran", "quraan", "qoran", "koran", "coran", "kuran", "mushaf", "القران", "قران", "المصحف", "مصحف",
        "suras", "surahs", "sourates", "sureler", "سورتي", "سورتا", "سورتان",
        "tilawah", "tilawat", "tilawa", "تلاوه", "التلاوه", "تلاوات", "murattal", "mujawwad", "المرتل", "المجود",
        "juz", "juzz", "djuz", "hizb", "ayatul", "ruqyah", "ruqya", "الرقيه",
        "tarawih", "taraweeh", "التراويح", "تراويح",
    ]
    private static let throneWords: Set<String> = ["kursi", "kursiy", "الكرسي"]
    private static let verseWords: Set<String> = ["ayat", "ayah", "ayatu", "ayet", "ايه", "الايه"]
    private static let otherRecordingWords: Set<String> = [
        "live", "tarawih", "taraweeh", "tahajjud", "التراويح", "تراويح", "التهجد", "مباشر",
        "translation", "translated", "traduction", "mealli", "ترجمه", "مترجم", "مترجمه",
        "tafsir", "tafseer", "tafsire", "tefsir", "tefsiri", "تفسير", "التفسير",
        "dua", "duaa", "duas", "doua", "دعا", "الدعا", "ادعيه",
        "adhan", "azan", "athan", "adhaan", "azaan", "ezan", "اذان", "الاذان",
        "mujawwad", "mujawad", "mojawwad", "mujawwed", "مجود", "المجود", "مجوده", "تجويد", "التجويد",
        "muallim", "mualim", "muallem", "moallim", "moallem", "معلم", "المعلم",
        "kids", "children", "child", "enfants", "اطفال", "الاطفال", "للاطفال", "طفل", "الطفل",
        "warsh", "warch", "ورش", "qalun", "qaloon", "qaloun", "قالون", "duri", "doori", "الدوري",
        "susi", "soosi", "السوسي", "shubah", "شعبه", "khalaf", "خلف",
    ]
    private static let neutralWords: Set<String> = ["holy", "quran", "alquran", "القران", "الكريم", "full", "كامله"]
    private static let partWords: Set<String> = [
        "part", "parts", "pt", "partie", "teil", "juz", "juzz", "djuz", "hizb", "page", "pages",
        "ayah", "ayat", "aya", "ayet", "ayahs", "verse", "verses", "verset", "versets", "vers",
        "جزء", "الجزء", "حزب", "الحزب", "ربع", "ايه", "الايه", "ايات", "الايات", "من",
    ]
    private static let numberLabels: Set<String> = ["no", "nr", "number", "numero", "رقم"]

    private struct Reading {
        var isRecitation = false
        var surahs: Set<Int> = []
    }

    private struct SurahMention {
        var names: Set<Int> = []
        var number: Int?
        var followsNumber = false
        var isContradicting = false

        var isClear: Bool { !names.isEmpty || number != nil || followsNumber || isContradicting }
    }

    private let reciters: [Reciter.ID: Reciter]
    private let reciterNames: ReciterNames
    private let surahNames = SurahNames()

    public init(reciters: [Reciter]) {
        self.reciters = Dictionary(uniqueKeysWithValues: reciters.map { ($0.id, $0) })
        reciterNames = ReciterNames(reciters)
    }

    public func kind(of track: TrackInfo) -> TrackKind {
        let title = TrackWords.parts(of: track.title)
        let artist = TrackWords.parts(of: track.artist)
        let album = TrackWords.parts(of: track.album)
        let release = Set((title + album).joined())

        var mentioned = reciters(in: artist, withSurnames: true)
            .union(reciters(in: title + album, withSurnames: false))
        guard !mentioned.isEmpty || hasQuranWord(in: release.union(artist.joined()))
            || read(title, by: nil).isRecitation || read(album, by: nil).isRecitation
        else { return .song }
        mentioned.formUnion(reciters(in: title + album, withSurnames: true))

        let credited = Set(artist.compactMap(reciterNames.reciter(named:)))
        guard mentioned.count == 1, credited == mentioned,
              let reciter = credited.first.flatMap({ reciters[$0] }),
              Self.otherRecordingWords.isDisjoint(with: release)
        else { return .unknownRecitation }

        let fitting = read(title, by: reciter.id).surahs.filter { reciter.isLength(track.length, ofSurah: $0) }
        guard fitting.count == 1, let surah = fitting.first else { return .unknownRecitation }
        return .recitation(reciter: reciter.id, surah: surah)
    }

    private func reciters(in parts: [[String]], withSurnames: Bool) -> Set<Reciter.ID> {
        parts.reduce(into: []) { $0.formUnion(reciterNames.mentioned(in: $1, withSurnames: withSurnames)) }
    }

    private func hasQuranWord(in words: Set<String>) -> Bool {
        !Self.quranWords.isDisjoint(with: words)
            || !Self.throneWords.isDisjoint(with: words) && !Self.verseWords.isDisjoint(with: words)
    }

    private func read(_ title: [[String]], by reciter: Reciter.ID?) -> Reading {
        let nameWords = reciter.map(reciterNames.words) ?? []
        let parts = reciter == nil ? title : title.map { part in
            reciterNames.withoutNames(part).filter {
                !nameWords.contains($0) || !surahNames.surahs(spelled: [$0]).isEmpty
            }
        }
        let words = Array(parts.joined())
        let trackNumber = title.first?.first.flatMap(surahOfTrackNumber)

        var mentions: [SurahMention] = []
        var isRecitation = false
        for (position, part) in parts.enumerated() {
            for index in part.indices {
                guard let mention = mention(at: index, in: part, opensTitle: position == 0) else { continue }
                mentions.append(mention)
                isRecitation = isRecitation || mention.isClear || Self.surahWords.contains(part[index])
            }
        }

        var names = mentions.reduce(into: Set<Int>()) { $0.formUnion($1.names) }
        if names.isEmpty { names = surahsNamed(byWholePartsOf: parts, reciterWords: nameWords) }
        isRecitation = isRecitation || trackNumber != nil && !names.isEmpty

        let numbers = Set(mentions.compactMap(\.number) + [trackNumber].compactMap { $0 })
        let hasSurahNumber = mentions.contains { $0.number != nil }
        return Reading(
            isRecitation: isRecitation,
            surahs: mentions.contains(where: \.isContradicting)
                ? [] : surahs(named: names, numbered: numbers, byTrackNumberOnly: !hasSurahNumber, in: words)
        )
    }

    private func surahs(
        named names: Set<Int>, numbered numbers: Set<Int>, byTrackNumberOnly: Bool, in words: [String]
    ) -> Set<Int> {
        guard numbers.count < 2 else { return [] }
        if names.isEmpty {
            return byTrackNumberOnly && !words.dropFirst().allSatisfy(isNeutral) ? [] : numbers
        }
        if !numbers.isEmpty { return names.intersection(numbers) }
        let isPart = words.contains { Int($0) != nil || Self.partWords.contains($0) }
        return names.count > 1 && isPart ? [] : names
    }

    private func surahsNamed(byWholePartsOf parts: [[String]], reciterWords: Set<String>) -> Set<Int> {
        func named(_ parts: [[String]]) -> Set<Int> {
            parts.reduce(into: []) {
                $0.formUnion(surahNames.surahs(named: $1.filter { Int($0) == nil && !isNeutral($0) }))
            }
        }
        let names = named(parts.filter { !reciterWords.isSuperset(of: $0) })
        return names.isEmpty ? named(parts) : names
    }

    private func mention(at index: Int, in words: [String], opensTitle: Bool) -> SurahMention? {
        let word = words[index]
        let before = words[..<index]
        if Self.surahWordsAfterTheName.contains(word) {
            return SurahMention(names: surahNames.surahs(endingWith: before))
        }
        let isGerman = word == Self.germanSurahWord && index == 0 && opensTitle
        guard isGerman || Self.surahWords.contains(word) || Self.ambiguousSurahWords.contains(word) else { return nil }

        var after = words[(index + 1)...]
        if let label = after.first, Self.numberLabels.contains(label) { after = after.dropFirst() }
        let number = after.first.flatMap(Int.init).flatMap(Self.surah)
        if number != nil { after = after.dropFirst() }

        let following = surahNames.surahs(startingWith: after)
        let preceding = surahNames.surahs(endingWith: before)
        let both = following.intersection(preceding)
        return SurahMention(
            names: both.isEmpty ? following.union(preceding) : both,
            number: number,
            followsNumber: before.last.flatMap(Int.init).flatMap(Self.surah) != nil,
            isContradicting: both.isEmpty && !following.isEmpty && !preceding.isEmpty
        )
    }

    private func isNeutral(_ word: String) -> Bool {
        Self.neutralWords.contains(word) || Self.surahWords.contains(word) || Self.ambiguousSurahWords.contains(word)
    }

    private func surahOfTrackNumber(_ word: String) -> Int? {
        word.count == 3 ? Int(word).flatMap(Self.surah) : nil
    }

    private static func surah(_ number: Int) -> Int? {
        (1...114).contains(number) ? number : nil
    }
}

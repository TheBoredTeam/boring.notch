import Foundation

public struct QuranText: Sendable {
    public static let bundled: QuranText = {
        do {
            return QuranText(file: String(decoding: try bundledData(), as: UTF8.self))
        } catch {
            fatalError("quran-simple.txt cannot be read: \(error)")
        }
    }()

    let surahs: [[String]]

    var surahCount: Int { surahs.count }

    private init(file: String) {
        var surahs: [[String]] = []
        for line in file.unicodeScalars.split(separator: "\n") where line.first != "#" {
            let fields = line.split(separator: "|", maxSplits: 2)
            guard fields.count == 3, let surah = Int(String(fields[0])) else {
                fatalError("quran-simple.txt has a line that is not surah|verse|text")
            }
            if surah > surahs.count { surahs.append([]) }
            surahs[surah - 1].append(String(fields[2]))
        }
        self.surahs = surahs
    }

    static func bundledData() throws -> Data {
        guard let url = Bundle.module.url(forResource: "quran-simple", withExtension: "txt") else {
            fatalError("quran-simple.txt is missing from the SakinaKit bundle")
        }
        return try Data(contentsOf: url)
    }

    public func verseCount(of surah: Int) -> Int {
        surahs[surah - 1].count
    }

    public func verse(_ number: Int, of surah: Int) -> String {
        surahs[surah - 1][number - 1]
    }

    public func basmalah(of surah: Int) -> String? {
        splitFirstVerse(of: surah)?.basmalah
    }

    public func verseWithoutBasmalah(_ number: Int, of surah: Int) -> String {
        if number == 1, let first = splitFirstVerse(of: surah) {
            return first.rest
        }
        return verse(number, of: surah)
    }

    private func splitFirstVerse(of surah: Int) -> (basmalah: String, rest: String)? {
        guard surah != 1, surah != 9 else { return nil }
        let scalars = verse(1, of: surah).unicodeScalars
        let parts = scalars.split(separator: " ", maxSplits: 4)
        let rest = parts[4]
        return (String(scalars[..<scalars.index(before: rest.startIndex)]), String(rest))
    }
}

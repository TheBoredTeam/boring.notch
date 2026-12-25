import CryptoKit
import Foundation
@testable import SakinaKit
import Testing

struct QuranTextTests {
    private let text = QuranText.bundled
    private let split = (1...114).filter { $0 != 1 && $0 != 9 }

    private func words(_ verse: String) -> [String] {
        verse.unicodeScalars.split(separator: " ").map { String($0) }
    }

    private func folded(_ words: some Sequence<String>) -> [[UInt8]] {
        words.map { Array(SearchFolding.fold($0).utf8) }
    }

    @Test func bundledFileIsTanzilsFile() throws {
        let digest = SHA256.hash(data: try QuranText.bundledData())
        #expect(
            digest.map { String(format: "%02x", $0) }.joined()
                == "f3268cfe7a400add8a8024fe23368d66f58cc8baa51773fe94e323625c66344b"
        )
    }

    @Test func has6236Verses() throws {
        let file = String(decoding: try QuranText.bundledData(), as: UTF8.self)
        var lastNumbers: [Int: Int] = [:]
        for line in file.split(separator: "\n") where !line.hasPrefix("#") {
            let fields = line.split(separator: "|")
            let surah = try #require(Int(fields[0]))
            let verse = try #require(Int(fields[1]))
            lastNumbers[surah] = verse
        }

        #expect(text.surahCount == 114)
        #expect(lastNumbers.count == 114)
        for (surah, last) in lastNumbers {
            #expect(text.verseCount(of: surah) == last)
        }
        #expect((1...114).map { text.verseCount(of: $0) }.reduce(0, +) == 6236)
    }

    @Test func basmalahAndRestMakeTheWholeVerse() throws {
        #expect(split.count == 112)
        let first = folded(words(text.verse(1, of: 1)))
        for surah in split {
            let basmalah = try #require(text.basmalah(of: surah))
            let rest = text.verseWithoutBasmalah(1, of: surah)

            #expect(Array("\(basmalah) \(rest)".utf8) == Array(text.verse(1, of: surah).utf8))
            #expect(folded(words(basmalah)) == first)
        }
    }

    @Test func fatihaAndTawbaHaveNoSeparateBasmalah() {
        for surah in [1, 9] {
            #expect(text.basmalah(of: surah) == nil)
            #expect(Array(text.verseWithoutBasmalah(1, of: surah).utf8) == Array(text.verse(1, of: surah).utf8))
        }
        #expect(Array(text.verseWithoutBasmalah(2, of: 2).utf8) == Array(text.verse(2, of: 2).utf8))
    }

    @Test func surahs95And97SplitToo() {
        let basmalah = folded(words(text.verse(1, of: 1)))
        for surah in [95, 97] {
            let rest = words(text.verseWithoutBasmalah(1, of: surah))

            #expect(!rest.isEmpty)
            #expect(folded(rest.prefix(basmalah.count)) != basmalah)
        }
    }
}

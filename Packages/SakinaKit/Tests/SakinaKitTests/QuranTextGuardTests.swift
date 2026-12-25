import Foundation
@testable import SakinaKit
import Testing

struct QuranTextGuardTests {
    private let text = QuranText.bundled
    private static let quranGuard = QuranTextGuard(text: .bundled)

    private func words(_ number: Int, of surah: Int) -> [String] {
        text.verse(number, of: surah).unicodeScalars.split(separator: " ").map { String($0) }
    }

    private func isQuran(_ lines: [String]) -> Bool {
        Self.quranGuard.containsQuran(lines)
    }

    private func line(_ words: some Sequence<String>) -> String {
        words.joined(separator: " ")
    }

    @Test func findsAVerseWithoutMarks() {
        #expect(isQuran([SearchFolding.fold(text.verse(2, of: 67))]))
    }

    @Test func findsPartOfAVerse() {
        #expect(isQuran(["a line of an English song", line(words(2, of: 67)[2...6])]))
    }

    @Test func findsWordsThatRunIntoTheNextVerse() {
        #expect(isQuran([line(words(1, of: 67).suffix(2) + words(2, of: 67).prefix(2))]))
    }

    @Test func findsUthmaniSpelling() {
        let verse = text.verse(2, of: 1).unicodeScalars
        var scalars = String.UnicodeScalarView()
        scalars.append(contentsOf: verse.filter { $0 != "\u{0627}" })
        let uthmani = String(scalars)
        let removed = verse.count - scalars.count

        #expect(removed > 0)
        #expect(isQuran([uthmani]))
    }

    @Test func ignoresThreeWords() {
        let verse = words(2, of: 67)

        #expect(!isQuran([line(verse[2...4])]))
        #expect(isQuran([line(verse[2...5])]))
    }

    @Test func matchesOnlyWholeWords() throws {
        var part = Array(SearchFolding.fold(line(words(2, of: 67)[2...6])).unicodeScalars)
        let dropped: Set<Unicode.Scalar> = ["\u{0621}", "\u{0627}"]
        let firstComparedLetter = try #require(part.firstIndex { !dropped.contains($0) })
        part.remove(at: firstComparedLetter)
        var scalars = String.UnicodeScalarView()
        scalars.append(contentsOf: part)

        #expect(!isQuran([String(scalars)]))
    }

    @Test func ordinaryLinesAreNotQuran() {
        #expect(!isQuran(["هذا سطر عادي من أغنية جديدة", "a line of an English song"]))
        #expect(!isQuran([]))
    }
}

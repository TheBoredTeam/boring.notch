import AppKit
import CoreText
import Foundation
@testable import SakinaKit
import SwiftUI
import Testing

struct DhikrFontTests {
    private static let marks = Set<UInt16>(0x064B...0x0652).union([0x0670])

    private var texts: [String] {
        let sets: [AdhkarSetID] = [.morning, .evening, .afterPrayer]
        return sets.flatMap { AdhkarLibrary.steps(in: $0, after: .fajr) }.map(\.text) + AdhkarLibrary.tasbeehPhrases
    }

    @Test func theBundledFontIsUsed() throws {
        let font = try #require(DhikrFont.font(size: 19))
        #expect(CTFontCopyPostScriptName(font) as String == DhikrFont.name)
        #expect(CTFontGetSize(font) == 19)
        #expect(Font.dhikr(size: 19) == Font(font))
        #expect(NSFont.dhikr(size: 19).fontName == DhikrFont.name)
        #expect(NSFont.dhikr(size: 19).pointSize == 19)
    }

    @Test func itHasEveryCharacterOfTheTexts() throws {
        let font = try #require(DhikrFont.font(size: 19))
        let characters = Set(texts.joined().unicodeScalars).filter { $0 != "\n" }
        #expect(characters.count > 40)
        for character in characters {
            var units = Array(String(character).utf16)
            var glyphs = [CGGlyph](repeating: 0, count: units.count)
            #expect(CTFontGetGlyphsForCharacters(font, &units, &glyphs, units.count), "\(character.value)")
        }
    }

    @Test func everyMarkIsDrawnAtItsLetter() throws {
        let font = try #require(DhikrFont.font(size: 19))
        for text in texts {
            for word in text.split(whereSeparator: \.isWhitespace) {
                #expect(strayMarks(in: String(word), font: font).isEmpty, "\(word)")
            }
        }
    }

    @Test func aMarkBesideItsLetterIsNoticed() throws {
        let system = try #require(CTFontCreateUIFontForLanguage(.system, 19, "ar" as CFString))
        #expect(strayMarks(in: "الْفَلَقِ", font: system).count == 1)
    }

    private func strayMarks(in word: String, font: CTFont) -> [UInt16] {
        let units = Array(word.utf16)
        let line = CTLineCreateWithAttributedString(NSAttributedString(
            string: word, attributes: [NSAttributedString.Key(kCTFontAttributeName as String): font]
        ))
        var letters: [Int: CGRect] = [:]
        var marks: [(index: Int, ink: CGRect)] = []
        for run in CTLineGetGlyphRuns(line) as? [CTRun] ?? [] {
            for glyph in 0..<CTRunGetGlyphCount(run) {
                let range = CFRange(location: glyph, length: 1)
                var index = 0
                CTRunGetStringIndices(run, range, &index)
                let ink = CTRunGetImageBounds(run, nil, range)
                if Self.marks.contains(units[index]) {
                    marks.append((index, ink))
                } else {
                    letters[index] = letters[index].map { $0.union(ink) } ?? ink
                }
            }
        }
        return marks.filter { mark in
            guard let letter = letters.keys.filter({ $0 < mark.index }).max().flatMap({ letters[$0] }) else { return true }
            return mark.ink.midX < letter.minX - 1 || mark.ink.midX > letter.maxX + 1
        }
        .map { units[$0.index] }
    }
}

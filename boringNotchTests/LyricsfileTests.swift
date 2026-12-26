//
//  LyricsfileTests.swift
//  boringNotchTests
//

import XCTest

@testable import boringNotch

final class LyricsfileTests: XCTestCase {

    private let sample = """
    version: '1.0'
    metadata:
      title: Song
      duration_ms: 20000
    lines:
    - text: 'It''s espresso '
      start_ms: 1000
      end_ms: 3000
      words:
      - text: "It's "
        start_ms: 1000
      - text: es
        start_ms: 1500
        end_ms: 1800
      - text: "pres\\u0073o "
        start_ms: 1800
        end_ms: 2500
    - text: ""
      start_ms: 4000
      words: []
    - text: "Say \\"so\\""
      start_ms: 11000
    plain: |-
      It's espresso
      : not lyrics
    """

    func testParsesLinesAndWords() throws {
        let lines = try XCTUnwrap(Lyricsfile.parse(sample.replacingOccurrences(of: "\n", with: "\r\n")))

        XCTAssertEqual(lines.map(\.text), ["It's espresso", "", "Say \"so\""])
        XCTAssertEqual(lines.map(\.start), [1, 4, 11])
        XCTAssertEqual(lines[0].words.map(\.text), ["It's ", "es", "presso "])
        // A missing end is the start of the next word.
        XCTAssertEqual(lines[0].words.map(\.end), [1.5, 1.8, 2.5])
        XCTAssertTrue(lines[2].words.isEmpty)
    }

    func testRejectsAnythingElse() {
        XCTAssertNil(Lyricsfile.parse("lines:\n- text: a\n  start_ms: 1"))
        XCTAssertNil(Lyricsfile.parse("version: '1.0'\nlines:\n- text: a"))
        XCTAssertNil(Lyricsfile.parse("version: '1.0'\nlines:\n- text: \"a\n  start_ms: 1"))
        XCTAssertNil(Lyricsfile.parse("version: '1.0'\nlines:\n- text: |-\n    a\n  start_ms: 1"))
        XCTAssertNil(Lyricsfile.parse("version: '1.0'\nlines:\n- text: a\n  start_ms: -1"))
    }

    func testNonsenseWordTimesDropOnlyThatLinesWords() throws {
        let yaml = sample.replacingOccurrences(of: "end_ms: 1800", with: "end_ms: 100")
        let lines = try XCTUnwrap(Lyricsfile.parse(yaml))

        XCTAssertTrue(lines[0].words.isEmpty)
        XCTAssertEqual(lines[0].start, 1)
    }

    // MARK: - Timeline and word timing

    func testSyllablesMapIntoTheLine() throws {
        let timeline = LyricsTimeline(lines: try XCTUnwrap(Lyricsfile.parse(sample)))
        let row = timeline.rows[0]
        let text = "It's espresso"
        let timing = try XCTUnwrap(LyricsWordTiming(text: text, words: row.words, lineStart: row.start, gap: nil))

        XCTAssertEqual(timing.words.map { String(text[$0.range]) }, ["It's", "es", "presso"])
        XCTAssertEqual(timing.words.map(\.start), [0, 0.5, 0.8])
        XCTAssertEqual(timing.duration, 1.5)
        XCTAssertNil(LyricsWordTiming(text: "Other words", words: row.words, lineStart: row.start, gap: nil))
    }

    func testDotsFollowTheLastSungWord() throws {
        let timeline = LyricsTimeline(lines: try XCTUnwrap(Lyricsfile.parse(sample)))

        XCTAssertEqual(timeline.rows.map(\.sungEnd), [2.5, nil, nil])
        XCTAssertEqual(timeline.rows[1].start, 2.5 + LyricsWordTiming.rest)
    }

    func testNextLineTakesOverBeforeItsTime() {
        func showsAt(lastWordEnd: Double) -> Double {
            let words = [Lyricsfile.Word(text: "a", start: 1, end: lastWordEnd)]
            let timeline = LyricsTimeline(lines: [
                .init(text: "a", start: 1, words: words),
                .init(text: "b", start: 3, words: [])
            ])
            return timeline.rows[1].showsAt
        }

        XCTAssertEqual(showsAt(lastWordEnd: 2), 2.4)
        XCTAssertEqual(showsAt(lastWordEnd: 2.3), 2.45, accuracy: 0.001)
        XCTAssertEqual(showsAt(lastWordEnd: 3), 2.5, accuracy: 0.001)
    }

    // MARK: - Search result choice

    private func chosen(_ results: [(id: Int, wordSync: Bool, duration: Double, length: Int)]) -> Int? {
        let json: [[String: Any]] = results.map {
            [
                "id": $0.id,
                "trackName": "t",
                "duration": $0.duration,
                "syncedLyrics": String(repeating: "a", count: $0.length),
                "hasWordSync": $0.wordSync,
                "lyricsfile": "x"
            ]
        }
        return LyricsService.findBestMatch(in: json, title: "t", artist: "", duration: 200)?["id"] as? Int
    }

    func testWordSyncedEntryWinsAmongEqualMatches() {
        XCTAssertEqual(chosen([(1, false, 200, 120), (2, true, 201, 100)]), 2)
        XCTAssertEqual(chosen([(1, true, 202, 100), (2, true, 200, 100)]), 2)
    }

    func testWordSyncDoesNotOutweighDurationOrCompleteness() {
        XCTAssertEqual(chosen([(1, false, 200, 100), (2, true, 240, 100)]), 1)
        XCTAssertEqual(chosen([(1, false, 200, 500), (2, true, 200, 100)]), 1)
        XCTAssertEqual(chosen([(1, true, 200, 100), (2, false, 200, 500)]), 2)
    }
}

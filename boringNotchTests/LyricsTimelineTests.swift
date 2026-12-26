//
//  LyricsTimelineTests.swift
//  boringNotchTests
//

import XCTest

@testable import boringNotch

final class LyricsTimelineTests: XCTestCase {

    private func timeline(_ lines: [(time: Double, text: String)], breaks: [Double] = []) -> LyricsTimeline {
        LyricsTimeline(lines: lines, breakTimes: breaks)
    }

    // MARK: - Active row

    func testActiveRowSelection() {
        let lines = timeline([(2, "a"), (4, "b"), (6, "c")])

        // A row takes over a little before its time.
        XCTAssertNil(lines.activeIndex(at: 1.7))
        XCTAssertEqual(lines.activeIndex(at: 1.75), 0)
        XCTAssertEqual(lines.activeIndex(at: 5), 1)
        XCTAssertEqual(lines.activeIndex(at: 100), 2)
    }

    func testDuplicateTimestampsPickTheLast() {
        let lines = timeline([(1, "a"), (3, "b"), (3, "c"), (5, "d")])

        XCTAssertEqual(lines.activeIndex(at: 3), 2)
        XCTAssertEqual(lines.nextChange(after: 3), 4.75)
    }

    func testEmptyTimeline() {
        let empty = timeline([])

        XCTAssertFalse(empty.hasLines)
        XCTAssertNil(empty.activeIndex(at: 10))
        XCTAssertNil(empty.nextChange(after: 0))
    }

    func testNextChange() {
        let lines = timeline([(2, "a"), (4, "b")])

        XCTAssertEqual(lines.nextChange(after: 0), 1.75)
        XCTAssertEqual(lines.nextChange(after: 2), 3.75)
        XCTAssertNil(lines.nextChange(after: 3.75))
    }

    // MARK: - Interludes

    func testLongIntroBecomesInterlude() {
        XCTAssertEqual(timeline([(5, "a")]).rows.map(\.kind), [.interlude, .line("a")])
        XCTAssertEqual(timeline([(4.9, "a")]).rows.map(\.kind), [.line("a")])
    }

    func testBreakMarkerNeedsFiveSecondsBeforeTheNextLine() {
        let long = timeline([(1, "a"), (10, "b")], breaks: [3, 4])
        let dots = 3 + LyricsWordTiming.rest
        XCTAssertEqual(long.rows.map(\.start), [1, dots, 10])
        XCTAssertEqual(long.rows.map(\.end), [dots, 10, nil])
        XCTAssertEqual(long.rows.map(\.sungEnd), [3, nil, nil])

        let short = timeline([(1, "a"), (20, "b")], breaks: [16])
        XCTAssertEqual(short.rows.map(\.start), [1, 20])
        XCTAssertEqual(short.rows.map(\.sungEnd), [16, nil])
    }

    func testLongGapWithoutMarkerIsEstimated() {
        XCTAssertEqual(timeline([(1, "a"), (13, "b")]).rows.map(\.start), [1, 7, 13])
        XCTAssertEqual(timeline([(1, "a"), (12, "b")]).rows.map(\.start), [1, 12])
    }

    func testNoteLinesAreMarkersAndTrailingMarkersAreDropped() {
        let rows = timeline([(1, "a"), (3, "♪ ♫"), (9, "b"), (20, "♪")], breaks: [30]).rows

        XCTAssertEqual(rows.map(\.kind), [.line("a"), .interlude, .line("b")])
        XCTAssertEqual(rows.map(\.start), [1, 3 + LyricsWordTiming.rest, 9])
        XCTAssertEqual(rows.map(\.sungEnd), [3, nil, 20])
    }

    // MARK: - Word fill

    private let spans: [ClosedRange<CGFloat>] = [0...20, 25...100]

    func testFillRunsFromStartToFinishWithoutGoingBack() {
        let timing = LyricsWordTiming(text: "go tomorrow", gap: 10)
        let edges = stride(from: 0, through: timing.duration, by: 0.05).map {
            timing.fillEdge(at: $0, spans: spans)
        }

        XCTAssertEqual(edges.first, 0)
        XCTAssertEqual(edges, edges.sorted())
        XCTAssertEqual(timing.fillEdge(at: timing.duration, spans: spans), 100, accuracy: 0.001)
        XCTAssertEqual(timing.fillEdge(at: timing.words[1].start, spans: spans), 25, accuracy: 0.001)
    }

    func testFilledLineRestsBeforeTheNextOne() {
        let text = "one two three four five six"

        XCTAssertEqual(LyricsWordTiming(text: text, gap: 3).duration, 3 - LyricsWordTiming.rest, accuracy: 0.001)
        // Too quick for the whole rest.
        XCTAssertEqual(LyricsWordTiming(text: text, gap: 1).duration, 0.55, accuracy: 0.001)
    }

    func testLongGapStretchesTheLineOnlySoFar() {
        let usual = LyricsWordTiming(text: "la la la la", gap: nil).duration

        XCTAssertEqual(usual, 4.1 * 0.32, accuracy: 0.001)
        XCTAssertEqual(LyricsWordTiming(text: "la la la la", gap: 10).duration, usual * 1.35, accuracy: 0.001)
        XCTAssertEqual(LyricsWordTiming(text: "a", gap: nil).duration, 1)
    }

    func testKnownEndSetsTheLength() {
        XCTAssertEqual(LyricsWordTiming(text: "la la", gap: 10, sungLength: 6).duration, 6)
        XCTAssertEqual(LyricsWordTiming(text: "la la", gap: nil, sungLength: 6).duration, 6)
        // The next line follows closely, so the rest still applies.
        XCTAssertEqual(
            LyricsWordTiming(text: "la la", gap: 4.2, sungLength: 4).duration,
            4.2 - LyricsWordTiming.rest,
            accuracy: 0.001
        )
    }

    func testLongerAndLastWordsTakeLonger() {
        func lengths(_ text: String) -> [Double] {
            LyricsWordTiming(text: text, gap: nil).words.map { $0.end - $0.start }
        }

        XCTAssertGreaterThan(lengths("tomorrow go now")[0], lengths("tomorrow go now")[1])
        XCTAssertGreaterThan(lengths("go go")[1], lengths("go go")[0])
    }

    func testPunctuationBeforeAQuoteStillPauses() {
        let words = LyricsWordTiming(text: "night,\" now", gap: nil).words

        XCTAssertGreaterThan(words[1].start, words[0].end)
    }

    func testSilentEndingsAreOnlyDroppedInEnglish() {
        func english(_ words: [Substring]) -> [Int] {
            words.map { LyricsWordTiming.syllableCount(of: $0, isEnglish: true) }
        }

        XCTAssertEqual(english(["love", "time,", "loved", "times", "don't", "you're", "the"]), [1, 1, 1, 1, 1, 1, 1])
        XCTAssertEqual(english(["little", "wanted", "wishes", "tables"]), [2, 2, 2, 2])
        XCTAssertEqual(LyricsWordTiming.syllableCount(of: "gece"), 2)
        XCTAssertEqual(LyricsWordTiming.syllableCount(of: "bile"), 2)
        XCTAssertEqual(LyricsWordTiming.syllableCount(of: "ışığında"), 4)
        XCTAssertEqual(LyricsWordTiming.syllableCount(of: "ありがとう"), 5)
    }

    func testLanguageComesFromTheWholeSong() {
        XCTAssertTrue(timeline([(1, "I will always love you"), (4, "and there is nothing you can do")]).isEnglish)
        XCTAssertFalse(timeline([(1, "Bu gece seni bekliyorum"), (4, "gelmesen bile seveceğim")]).isEnglish)
    }

    func testLongLineFollowsTheFillUntilItsEndShows() {
        func offset(_ edge: CGFloat) -> CGFloat {
            LyricsScroll.offset(edge: edge, textWidth: 300, stripWidth: 200, isStepped: false)
        }

        XCTAssertEqual(offset(100), 0)
        XCTAssertEqual(offset(150), 40, accuracy: 0.001)
        XCTAssertEqual(offset(300), 300 - (200 - LyricsScroll.trailingFade))
    }

    // MARK: - Search result choice

    func testTiedScoreSkipsOnlyClearlyTruncatedLyrics() {
        func best(_ lengths: [Int]) -> Int? {
            let results: [[String: Any]] = lengths.map { ["syncedLyrics": String(repeating: "a", count: $0)] }
            let match = LyricsService.findBestMatch(in: results, title: "t", artist: "")
            return (match?["syncedLyrics"] as? String)?.count
        }

        XCTAssertEqual(best([100, 500]), 500)
        XCTAssertEqual(best([300, 500]), 300)
    }

    func testMatchingDurationPicksThePlayingEdit() {
        let results: [[String: Any]] = [
            ["trackName": "t", "duration": 240.0],
            ["trackName": "t", "duration": 201.0]
        ]
        func best(duration: Double) -> Double? {
            let match = LyricsService.findBestMatch(in: results, title: "t", artist: "", duration: duration)
            return match?["duration"] as? Double
        }

        XCTAssertEqual(best(duration: 199), 201)
        XCTAssertEqual(best(duration: 0), 240)
    }

    func testFullerLyricsWinBetweenEntriesOfTheRightLength() {
        func best(_ entries: [(length: Int, duration: Double)], duration: Double) -> Int? {
            let results: [[String: Any]] = entries.map {
                ["trackName": "t", "duration": $0.duration, "syncedLyrics": String(repeating: "a", count: $0.length)]
            }
            let match = LyricsService.findBestMatch(in: results, title: "t", artist: "", duration: duration)
            return (match?["syncedLyrics"] as? String)?.count
        }

        XCTAssertEqual(best([(1000, 289), (1100, 289)], duration: 288), 1100)
        XCTAssertEqual(best([(1000, 289), (1020, 289)], duration: 288), 1000)
        XCTAssertEqual(best([(1000, 289), (1100, 240)], duration: 288), 1000)
        XCTAssertEqual(best([(1000, 289), (1100, 289)], duration: 0), 1000)
    }

    func testWordTimesWinOverFullerLyrics() {
        let timed: [String: Any] = [
            "trackName": "t", "duration": 200.0, "syncedLyrics": String(repeating: "a", count: 1000),
            "hasWordSync": true, "lyricsfile": "x"
        ]
        let fuller: [String: Any] = [
            "trackName": "t", "duration": 200.0, "syncedLyrics": String(repeating: "a", count: 1100)
        ]
        for results in [[timed, fuller], [fuller, timed]] {
            let match = LyricsService.findBestMatch(in: results, title: "t", artist: "", duration: 200)
            XCTAssertEqual(match?["hasWordSync"] as? Bool, true)
        }
    }

    // MARK: - LRC parsing

    func testBlankLRCLinesBecomeBreakTimes() {
        let parsed = LyricsService.parseLRC("[00:01.00] a\n[00:03.50]\n[00:10.00] b")

        XCTAssertEqual(parsed.lines.map(\.text), ["a", "b"])
        XCTAssertEqual(parsed.breakTimes, [3.5])
    }
}

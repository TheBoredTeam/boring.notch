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

        XCTAssertNil(lines.activeIndex(at: 1.9))
        XCTAssertEqual(lines.activeIndex(at: 2), 0)
        XCTAssertEqual(lines.activeIndex(at: 5), 1)
        XCTAssertEqual(lines.activeIndex(at: 100), 2)
    }

    func testDuplicateTimestampsPickTheLast() {
        let lines = timeline([(1, "a"), (3, "b"), (3, "c"), (5, "d")])

        XCTAssertEqual(lines.activeIndex(at: 3), 2)
        XCTAssertEqual(lines.nextChange(after: 3), 5)
    }

    func testEmptyTimeline() {
        let empty = timeline([])

        XCTAssertFalse(empty.hasLines)
        XCTAssertNil(empty.activeIndex(at: 10))
        XCTAssertNil(empty.nextChange(after: 0))
    }

    func testNextChange() {
        let lines = timeline([(2, "a"), (4, "b")])

        XCTAssertEqual(lines.nextChange(after: 0), 2)
        XCTAssertEqual(lines.nextChange(after: 2), 4)
        XCTAssertNil(lines.nextChange(after: 4))
    }

    // MARK: - Interludes

    func testLongIntroBecomesInterlude() {
        XCTAssertEqual(timeline([(5, "a")]).rows.map(\.kind), [.interlude, .line("a")])
        XCTAssertEqual(timeline([(4.9, "a")]).rows.map(\.kind), [.line("a")])
    }

    func testBreakMarkerNeedsFiveSecondsBeforeTheNextLine() {
        let long = timeline([(1, "a"), (10, "b")], breaks: [3, 4])
        XCTAssertEqual(long.rows.map(\.start), [1, 3, 10])
        XCTAssertEqual(long.rows.map(\.end), [3, 10, nil])

        let short = timeline([(1, "a"), (20, "b")], breaks: [16])
        XCTAssertEqual(short.rows.map(\.start), [1, 20])
    }

    func testLongGapWithoutMarkerIsEstimated() {
        XCTAssertEqual(timeline([(1, "a"), (13, "b")]).rows.map(\.start), [1, 7, 13])
        XCTAssertEqual(timeline([(1, "a"), (12, "b")]).rows.map(\.start), [1, 12])
    }

    func testNoteLinesAreMarkersAndTrailingMarkersAreDropped() {
        let rows = timeline([(1, "a"), (3, "♪ ♫"), (9, "b"), (20, "♪")], breaks: [30]).rows

        XCTAssertEqual(rows.map(\.kind), [.line("a"), .interlude, .line("b")])
        XCTAssertEqual(rows.map(\.start), [1, 3, 9])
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

    func testLineFinishesBeforeTheNextOne() {
        XCTAssertEqual(LyricsWordTiming(text: "one two three four five six", gap: 1).duration, 0.7, accuracy: 0.001)
        XCTAssertEqual(LyricsWordTiming(text: "one two three four five six", gap: 10).duration, 8 * 0.32 * 1.8, accuracy: 0.001)
    }

    func testWithoutAKnownEndTheNaturalLengthIsUsed() {
        XCTAssertEqual(LyricsWordTiming(text: "la la la la", gap: nil).duration, 4 * 0.32, accuracy: 0.001)
        XCTAssertEqual(LyricsWordTiming(text: "a", gap: nil).duration, 1)
    }

    func testLongerWordsTakeLonger() {
        let words = LyricsWordTiming(text: "go tomorrow", gap: nil).words

        XCTAssertGreaterThan(words[1].end - words[1].start, words[0].end - words[0].start)
        XCTAssertEqual(LyricsWordTiming.syllableCount(of: "ışığında"), 4)
        XCTAssertEqual(LyricsWordTiming.syllableCount(of: "ありがとう"), 5)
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

    // MARK: - LRC parsing

    func testBlankLRCLinesBecomeBreakTimes() {
        let parsed = LyricsService.parseLRC("[00:01.00] a\n[00:03.50]\n[00:10.00] b")

        XCTAssertEqual(parsed.lines.map(\.text), ["a", "b"])
        XCTAssertEqual(parsed.breakTimes, [3.5])
    }
}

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

    // MARK: - Long lines

    func testOnlyLinesWiderThanTheStripPan() throws {
        XCTAssertNil(LyricsPan(textWidth: 200, stripWidth: 200, start: 0, end: 10))

        let pan = try XCTUnwrap(LyricsPan(textWidth: 300, stripWidth: 200, start: 10, end: 20))
        XCTAssertEqual(pan.offset(at: 1), 0)
        XCTAssertEqual(pan.offset(at: 5.5), pan.distance / 2, accuracy: 0.001)
        XCTAssertEqual(pan.offset(at: 10), pan.distance)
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

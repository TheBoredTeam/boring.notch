import Foundation
@testable import SakinaKit
import Testing

struct SyncedLyricsTests {
    private static let quranGuard = QuranTextGuard(text: .bundled)
    private static let track = TrackInfo(title: "Paper Boats", artist: "The Inventors", album: "Made Up", length: 200)
    private static let synced = "[00:01.00]first invented line\n[00:05.00]second invented line"

    private var quranLine: String {
        QuranText.bundled.verse(2, of: 67).unicodeScalars
            .split(separator: " ").prefix(5).map { String($0) }.joined(separator: " ")
    }

    private func record(
        _ duration: Double, synced: String? = nil, plain: String? = nil, instrumental: Bool = false
    ) -> [String: Any] {
        [
            "duration": duration, "instrumental": instrumental,
            "syncedLyrics": synced ?? NSNull(), "plainLyrics": plain ?? NSNull()
        ]
    }

    private func json(_ object: Any) throws -> Data {
        try JSONSerialization.data(withJSONObject: object)
    }

    private func get(_ record: [String: Any]) throws -> TrackLyrics? {
        lyrics(in: LRCLIB.answer(fromGet: try json(record), track: Self.track, quranGuard: Self.quranGuard))
    }

    private func search(_ records: [[String: Any]]) throws -> TrackLyrics? {
        lyrics(in: LRCLIB.answer(fromSearch: try json(records), track: Self.track, quranGuard: Self.quranGuard))
    }

    private func lyrics(in answer: LRCLIB.Answer) -> TrackLyrics? {
        if case .lyrics(let lyrics) = answer { lyrics } else { nil }
    }

    private func parsed(_ lrc: String) throws -> TrackLyrics {
        .synced(try #require(SyncedLyrics(lrc: lrc)))
    }

    private func line(_ start: TimeInterval, _ text: String) -> SyncedLyrics.Line {
        SyncedLyrics.Line(start: start, text: text)
    }

    @Test(arguments: [("[01:02.5]", 62.5), ("[01:02.50]", 62.5), ("[01:02.500]", 62.5), ("[01:02]", 62)])
    func readsStamps(stamp: String, start: TimeInterval) throws {
        let lyrics = try #require(SyncedLyrics(lrc: "\(stamp) invented"))

        #expect(lyrics.lines(at: start).current == line(start, "invented"))
        #expect(lyrics.lines(at: start - 0.001).current == nil)
    }

    @Test func twoStampsOnOneLineGiveTwoLinesInOrder() throws {
        let lyrics = try #require(SyncedLyrics(lrc: "[00:30.00][00:10.00]again\n[00:20.00]between [softly]"))

        #expect(lyrics.lines(at: 10).current == line(10, "again"))
        #expect(lyrics.lines(at: 10).next == line(20, "between [softly]"))
        #expect(lyrics.lines(at: 20).next == line(30, "again"))
        #expect(lyrics.lines(at: 30).next == nil)
    }

    @Test func dropsTags() throws {
        let tagged = "[ar:Nobody]\n[ti:Nothing]\n[length: 03:20]\n[00:01.00]invented"

        #expect(SyncedLyrics(lrc: tagged) == SyncedLyrics(lrc: "[00:01.00]invented"))
    }

    @Test func readsWindowsLineEnds() {
        let unix = SyncedLyrics(lrc: Self.synced)

        #expect(SyncedLyrics(lrc: Self.synced.replacingOccurrences(of: "\n", with: "\r\n")) == unix)
    }

    @Test(arguments: [("+500", 9.5), ("500", 9.5), ("-500", 10.5), ("20000", 0)])
    func appliesTheOffset(offset: String, start: TimeInterval) throws {
        let lyrics = try #require(SyncedLyrics(lrc: "[offset:\(offset)]\r\n[00:10.00]invented"))

        #expect(lyrics.lines(at: 60).current == line(start, "invented"))
    }

    @Test(arguments: ["", "no stamps here", "[ar:Nobody]", "[00:01.00]\n[00:02.00]  ", "[1:02:03]too long"])
    func refusesTextWithoutTimedLines(lrc: String) {
        #expect(SyncedLyrics(lrc: lrc) == nil)
    }

    @Test func emptyStampedLineClearsTheText() throws {
        let lyrics = try #require(SyncedLyrics(lrc: "[00:01.00]one\n[00:04.00]\n[00:09.00]two"))

        #expect(lyrics.lines(at: 4).current == nil)
        #expect(lyrics.lines(at: 4).next == line(9, "two"))
        #expect(lyrics.lines(at: 2).next == line(9, "two"))
        #expect(lyrics.nextChange(after: 1) == 4)
    }

    @Test func beforeTheFirstLineOnlyNextExists() throws {
        let lyrics = try #require(SyncedLyrics(lrc: Self.synced))

        #expect(lyrics.lines(at: 0).current == nil)
        #expect(lyrics.lines(at: 0).next == line(1, "first invented line"))
        #expect(lyrics.nextChange(after: 0) == 1)
        #expect(lyrics.nextChange(after: 1) == 5)
        #expect(lyrics.nextChange(after: 5) == nil)
    }

    @Test func searchTakesTheClosestLengthOfAKind() throws {
        let plain = try search([record(202, plain: "farther"), record(200.5, plain: "nearest")])
        let synced = try search([
            record(202, synced: "[00:01.00]farther"), record(199, synced: Self.synced)
        ])

        #expect(plain == .plain("nearest"))
        #expect(try synced == parsed(Self.synced))
    }

    @Test func searchTakesSyncedBeforeANearerPlain() throws {
        let result = try search([record(200, plain: "nearer"), record(202, synced: Self.synced)])

        #expect(try result == parsed(Self.synced))
    }

    @Test func searchSkipsResultsWithoutWords() throws {
        let result = try search([
            record(200, instrumental: true), record(200, plain: "  \n"), record(201, plain: "words")
        ])

        #expect(result == .plain("words"))
    }

    @Test func lengthLimitIsTwoSeconds() throws {
        for duration in [197.5, 202.5] {
            #expect(try search([record(duration, synced: Self.synced)]) == nil)
            #expect(try get(record(duration, synced: Self.synced)) == nil)
        }
        for duration in [198.0, 202.0] {
            #expect(try search([record(duration, plain: "words")]) == .plain("words"))
            #expect(try get(record(duration, plain: "words")) == .plain("words"))
        }
    }

    @Test func getPrefersSyncedAndFallsBackToPlain() throws {
        #expect(try get(record(200, synced: Self.synced, plain: "words")) == parsed(Self.synced))
        #expect(try get(record(200, synced: "not timed", plain: "words")) == .plain("words"))
        #expect(try get(record(200, synced: "not timed", plain: "")) == nil)
        #expect(try get(record(200)) == nil)
    }

    @Test func quranIsToldApartFromNothing() throws {
        let inSynced = record(200, synced: "[00:01.00]an invented line\n[00:05.00]\(quranLine)")
        let inPlain = record(200, plain: "an invented line\r\n\(quranLine)")
        let inUnreadSynced = record(200, synced: quranLine, plain: "an invented line")
        let besideSynced = record(200, synced: Self.synced, plain: quranLine)

        for result in [inSynced, inPlain, inUnreadSynced, besideSynced] {
            #expect(LRCLIB.answer(fromGet: try json(result), track: Self.track, quranGuard: Self.quranGuard) == .quran)
            #expect(LRCLIB.answer(fromSearch: try json([result]), track: Self.track, quranGuard: Self.quranGuard) == .quran)
        }
    }

    @Test func quranInAnyResultWithinTheLimitGivesNothing() throws {
        let clean = record(200, synced: Self.synced)
        let beaten = try search([clean, record(202, plain: quranLine)])
        let unused = try search([clean, record(201, plain: quranLine, instrumental: true)])
        let tooFar = try search([clean, record(203, plain: quranLine)])

        #expect(beaten == nil)
        #expect(unused == nil)
        #expect(try tooFar == parsed(Self.synced))
    }

    @Test func instrumentalGivesNothing() throws {
        let instrumental = record(200, plain: "words", instrumental: true)

        #expect(try get(instrumental) == nil)
        #expect(try search([instrumental]) == nil)
    }

    @Test func unreadableAnswersGiveNothing() {
        let data = Data("Failed to deserialize query string".utf8)

        let get = LRCLIB.answer(fromGet: data, track: Self.track, quranGuard: Self.quranGuard)
        let search = LRCLIB.answer(fromSearch: data, track: Self.track, quranGuard: Self.quranGuard)

        #expect(get == .nothing)
        #expect(search == .nothing)
    }

    @Test func getRequestCarriesTheFourValues() throws {
        let track = TrackInfo(title: "أغنية & #1+1", artist: "A=B?", album: "New Songs", length: 199.6)
        let request = LRCLIB.getRequest(for: track, version: "1.2.3")

        #expect(request.value(forHTTPHeaderField: "User-Agent") == "Sakina v1.2.3 (https://github.com/obadasemary/sakina)")
        #expect(request.url?.absoluteString == "https://lrclib.net/api/get"
            + "?track_name=%D8%A3%D8%BA%D9%86%D9%8A%D8%A9%20%26%20%231%2B1"
            + "&artist_name=A%3DB%3F&album_name=New%20Songs&duration=200")
    }

    @Test(arguments: [
        ("Title", "Artist", 1.0, true), ("Title", "Artist", 0, false), ("", "Artist", 200, false),
        ("Title", "  ", 200, false)
    ] as [(String, String, Double, Bool)])
    func asksOnlyWhenAMatchIsPossible(title: String, artist: String, length: Double, possible: Bool) {
        let track = TrackInfo(title: title, artist: artist, album: "", length: length)

        #expect(LRCLIB.canAsk(for: track) == possible)
    }

    @Test func requestsLeaveOutWhatLRCLIBRefuses() {
        let track = TrackInfo(title: "Title", artist: "Artist", album: "", length: 0)

        #expect(LRCLIB.getRequest(for: track, version: "1").url?.query == "track_name=Title&artist_name=Artist")
    }

    @Test func searchRequestAsksByTitleAndArtist() {
        let request = LRCLIB.searchRequest(for: Self.track, version: "1.2.3")

        #expect(request.value(forHTTPHeaderField: "User-Agent") == "Sakina v1.2.3 (https://github.com/obadasemary/sakina)")
        #expect(request.url?.absoluteString
            == "https://lrclib.net/api/search?track_name=Paper%20Boats&artist_name=The%20Inventors")
    }

    @Test(arguments: [
        (429, "30", 30.0), (503, " 1 ", 1), (429, nil, 60), (429, "soon", 60), (429, "-5", 60),
        (503, "Fri, 25 Dec 2026 12:02:00 GMT", 120), (429, "Fri, 25 Dec 2026 11:00:00 GMT", 0),
        (429, "3600", 3600), (429, "86400", 3600), (503, "Sat, 26 Dec 2026 12:00:00 GMT", 3600)
    ] as [(Int, String?, TimeInterval)])
    func waitsAfterARefusal(status: Int, retryAfter: String?, wait: TimeInterval) throws {
        let now = try #require(ISO8601DateFormatter().date(from: "2026-12-25T12:00:00Z"))

        #expect(LRCLIB.retryDate(status: status, retryAfter: retryAfter, now: now) == now + wait)
    }

    @Test(arguments: [200, 404, 500])
    func otherStatusesSetNoWait(status: Int) {
        #expect(LRCLIB.retryDate(status: status, retryAfter: "30", now: Date()) == nil)
    }
}

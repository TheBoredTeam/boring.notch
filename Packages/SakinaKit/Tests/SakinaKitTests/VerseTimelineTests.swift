import Foundation
@testable import SakinaKit
import Testing

struct VerseTimelineTests {
    private let text = QuranText.bundled
    private let husary = "mahmoud-husary/r1"

    private func timing(surah: Int) throws -> [TimedVerse] {
        try #require(Recitations.timing(reciter: husary, surah: surah))
    }

    private func mulk() throws -> VerseTimeline {
        VerseTimeline(entries: try timing(surah: 67))
    }

    private func length(surah: Int) throws -> TimeInterval {
        try #require(Recitations.reciters.first { $0.id == husary }).length(ofSurah: surah)
    }

    private let repeated = VerseTimeline(entries: [
        TimedVerse(verse: -1, start: 1, end: 4),
        TimedVerse(verse: 1, start: 5, end: 15),
        TimedVerse(verse: 1, start: 20, end: 40),
        TimedVerse(verse: 2, start: 40, end: 50),
    ])

    @Test(arguments: [
        (0.0, .surahName), (0.3, .basmalah), (8.0, .basmalah), (8.85, .verse(1)),
        (22.0, .verse(1)), (23.88, .verse(2)), (9999, .verse(30)),
    ] as [(Double, VerseTimeline.Line)])
    func lineAt(time: Double, line: VerseTimeline.Line) throws {
        #expect(try mulk().line(at: time) == line)
    }

    @Test func istiadhaShowsTheSurahName() {
        #expect(repeated.line(at: 2) == .surahName)
        #expect(repeated.line(at: 4.5) == .surahName)
        #expect(repeated.line(at: 5) == .verse(1))
    }

    @Test func aRepeatedVerseStartsItsProgressAgain() {
        #expect(repeated.progress(at: 0) == 0)
        #expect(repeated.progress(at: 10) == 0.5)
        #expect(repeated.progress(at: 18) == 1)
        #expect(repeated.progress(at: 20) == 0)
        #expect(repeated.progress(at: 30) == 0.5)
        #expect(repeated.progress(at: 60) == 1)
        #expect(repeated.line(at: 30) == .verse(1))
    }

    @Test func findsTheTimeOfAProgress() {
        #expect(repeated.time(ofProgress: 0.5, at: 7) == 10)
        #expect(repeated.time(ofProgress: 0.9, at: 20) == 38)
        #expect(repeated.time(ofProgress: 0.5, at: 0) == 0)
    }

    @Test func nextChangeIsTheNextStart() throws {
        let mulk = try mulk()
        #expect(mulk.nextChange(after: 0) == 0.297)
        #expect(mulk.nextChange(after: 10) == 23.88)
        #expect(mulk.nextChange(after: 23.88) == 45.89)
        #expect(mulk.nextChange(after: 646.29) == nil)
        #expect(mulk.startOfNextVerse(at: 10) == 23.88)
        #expect(mulk.startOfNextVerse(at: 646.29) == nil)
        #expect(repeated.nextChange(after: 10) == 20)
    }

    @Test func previousGoesToTheStartOfThisVerseFirst() throws {
        let mulk = try mulk()
        #expect(mulk.startOfPreviousVerse(at: 30) == 23.88)
        #expect(mulk.startOfPreviousVerse(at: 26) == 8.85)
        #expect(mulk.startOfPreviousVerse(at: 23.88) == 8.85)
        #expect(mulk.startOfPreviousVerse(at: 2) == 0)
        #expect(mulk.startOfPreviousVerse(at: 0) == 0)
        #expect(repeated.startOfPreviousVerse(at: 8) == 1)
    }

    @Test func aVerseTakenTwiceIsOneStop() throws {
        let timeline = VerseTimeline(entries: try timing(surah: 37))
        #expect(timeline.line(at: 1718) == .verse(151))
        #expect(timeline.nextChange(after: 1707) == 1719.657)
        for time in [1707.0, 1718, 1720] {
            #expect(timeline.startOfNextVerse(at: time) == 1724.94)
        }
        #expect(timeline.startOfNextVerse(at: 1700) == 1706.69)
        #expect(timeline.startOfPreviousVerse(at: 1709) == 1690.26)
        #expect(timeline.startOfPreviousVerse(at: 1710) == 1706.69)
        #expect(timeline.startOfPreviousVerse(at: 1720) == 1706.69)
        #expect(timeline.startOfPreviousVerse(at: 1725) == 1706.69)
    }

    @Test func theBasmalahIsAStop() throws {
        let mulk = try mulk()
        #expect(mulk.startOfNextVerse(at: 0) == 0.297)
        #expect(mulk.startOfNextVerse(at: 0.297) == 8.85)
        #expect(mulk.startOfPreviousVerse(at: 10) == 0.297)
        #expect(mulk.startOfPreviousVerse(at: 5) == 0.297)
    }

    @Test(arguments: [0, -1, 115])
    func aSurahOutsideTheQuranHasNoText(surah: Int) throws {
        let mulk = try mulk()
        for line in [VerseTimeline.Line.surahName, .basmalah, .verse(1)] {
            #expect(mulk.text(of: line, surah: surah, in: text) == nil)
        }
    }

    @Test(arguments: [0, -1, 31])
    func aVerseOutsideTheSurahHasNoText(verse: Int) throws {
        #expect(try mulk().text(of: .verse(verse), surah: 67, in: text) == nil)
    }

    @Test func aLengthOneAndAHalfSecondsAwayGivesNil() throws {
        let length = try length(surah: 67)
        func timeline(_ audioLength: TimeInterval) -> VerseTimeline? {
            VerseTimeline(reciter: husary, surah: 67, audioLength: audioLength)
        }
        #expect(try timeline(length + 0.9) == mulk())
        #expect(try timeline(length - 0.9) == mulk())
        #expect(timeline(length + 1.5) == nil)
        #expect(timeline(length - 1.5) == nil)
    }

    @Test func withoutVersesThereIsNoTimeline() {
        #expect(VerseTimeline(reciter: "ahmad-ajmi/r1", surah: 67, audioLength: 476.9) == nil)
        #expect(VerseTimeline(reciter: "nobody/r1", surah: 67, audioLength: 673.1) == nil)
        #expect(VerseTimeline(reciter: husary, surah: 115, audioLength: 0) == nil)
    }

    @Test func seekingBackGivesTheEarlierVerse() throws {
        let mulk = try mulk()
        #expect(mulk.line(at: 50) == .verse(3))
        #expect(mulk.line(at: 10) == .verse(1))
        #expect(mulk.line(at: 1) == .basmalah)
    }

    @Test(arguments: [67, 95])
    func withAnEntryForTheBasmalahVerse1ComesWithoutIt(surah: Int) throws {
        let timeline = VerseTimeline(entries: try timing(surah: surah))
        let basmalah = try #require(timeline.text(of: .basmalah, surah: surah, in: text))
        let first = try #require(timeline.text(of: .verse(1), surah: surah, in: text))
        #expect(basmalah == text.basmalah(of: surah))
        #expect(first == text.verseWithoutBasmalah(1, of: surah))
        #expect("\(basmalah) \(first)".unicodeScalars.elementsEqual(text.verse(1, of: surah).unicodeScalars))
        #expect(timeline.text(of: .verse(2), surah: surah, in: text) == text.verse(2, of: surah))
        #expect(timeline.text(of: .surahName, surah: surah, in: text) == nil)
    }

    @Test func withoutThatEntryVerse1IsTheWholeLineOfTheFile() throws {
        let timeline = VerseTimeline(entries: try timing(surah: 67).filter { $0.verse != 0 })
        #expect(timeline.text(of: .verse(1), surah: 67, in: text) == text.verse(1, of: 67))
        #expect(timeline.line(at: 1) == .surahName)
    }

    @Test(arguments: [1, 9])
    func fatihaAndTawbaShowVerse1AsInTheFile(surah: Int) throws {
        let entries = try timing(surah: surah)
        for timeline in [
            VerseTimeline(entries: entries),
            VerseTimeline(entries: [TimedVerse(verse: 0, start: 0, end: 1)] + entries),
        ] {
            #expect(timeline.text(of: .verse(1), surah: surah, in: text) == text.verse(1, of: surah))
            #expect(timeline.text(of: .basmalah, surah: surah, in: text) == nil)
        }
    }
}

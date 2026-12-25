import Foundation
@testable import SakinaKit
import Testing

struct RecitationsTests {
    private func reciter(_ id: Reciter.ID) throws -> Reciter {
        try #require(Recitations.reciters.first { $0.id == id })
    }

    @Test func has25RecitersWithAllSurahs() {
        #expect(Recitations.reciters.count == 25)
        #expect(Set(Recitations.reciters.map(\.id)).count == 25)
        for reciter in Recitations.reciters {
            #expect((1...114).allSatisfy { reciter.length(ofSurah: $0) > 0 }, "\(reciter.id)")
        }
    }

    @Test(arguments: Recitations.reciters.map(\.id))
    func timingsFollowTheText(id: Reciter.ID) throws {
        let reciter = try reciter(id)
        for surah in 1...114 {
            let timing = Recitations.timing(reciter: id, surah: surah)
            #expect((timing != nil) == reciter.hasVerses(inSurah: surah), "surah \(surah)")
            guard let timing else { continue }
            #expect(timing.last?.verse == QuranText.bundled.verseCount(of: surah), "surah \(surah)")
            #expect(timing.allSatisfy { $0.start < $0.end }, "surah \(surah)")
            #expect(zip(timing, timing.dropFirst()).allSatisfy { $0.end <= $1.start }, "surah \(surah)")
        }
    }

    @Test func timesAreInSeconds() throws {
        let mulk = try #require(Recitations.timing(reciter: "mahmoud-husary/r1", surah: 67))
        #expect(mulk.first == TimedVerse(verse: 0, start: 0.297, end: 6.91))
        #expect(try reciter("mahmoud-husary/r1").length(ofSurah: 67) > 600)
    }

    @Test func ajmisMulkHasNoVerses() throws {
        #expect(try !reciter("ahmad-ajmi/r1").hasVerses(inSurah: 67))
        #expect(Recitations.timing(reciter: "ahmad-ajmi/r1", surah: 67) == nil)
    }

    @Test(arguments: [
        ("abdullah-juhani/r1", Array(1...114)), ("yasser-dosari/r1", [4]), ("maher-muaiqly/r1", [100]),
        ("ahmad-ajmi/r1", [42]),
    ])
    func filesWithAVariableBitrateHaveNoVerses(id: Reciter.ID, surahs: [Int]) throws {
        let reciter = try reciter(id)
        for surah in surahs {
            #expect(!reciter.hasVerses(inSurah: surah), "surah \(surah)")
            #expect(Recitations.timing(reciter: id, surah: surah) == nil, "surah \(surah)")
        }
    }

    @Test(arguments: [
        ("idrees-abkar/r1", [33]), ("maher-muaiqly/r1", [76]), ("ahmad-ajmi/r1", [3, 6, 7, 16, 24]),
        ("muhammad-tablawi/r1", [39]),
    ])
    func filesOfAnotherLengthHaveNoVerses(id: Reciter.ID, surahs: [Int]) throws {
        let reciter = try reciter(id)
        #expect(surahs.allSatisfy { !reciter.hasVerses(inSurah: $0) })
    }

    @Test func countsTheSurahsWithoutVerses() {
        let counts = Dictionary(uniqueKeysWithValues: Recitations.reciters.map { reciter in
            (reciter.id, (1...114).filter { !reciter.hasVerses(inSurah: $0) }.count)
        }).filter { $0.value > 0 }
        #expect(counts == [
            "maher-muaiqly/r1": 10,
            "saud-shuraim/r1": 2,
            "yasser-dosari/r1": 2,
            "nasser-qatami/r1": 15,
            "ahmad-ajmi/r1": 28,
            "abubakr-shatri/r1": 1,
            "hani-rifai/r1": 2,
            "muhammad-jibreel/r1": 2,
            "muhammad-tablawi/r1": 3,
            "idrees-abkar/r1": 21,
            "khalid-jalil/r1": 12,
            "bandar-baleela/r1": 3,
            "abdullah-juhani/r1": 114,
            "ali-jaber/r1": 1,
        ])
        #expect(counts.values.reduce(0, +) == 216)
    }

    @Test func juhaniKeepsHisStation() {
        #expect(QuranStations.all.contains { $0.id == "reciter-abdullah-juhani" })
    }

    @Test func rifaisKahfRepeatsVerse94() throws {
        let kahf = try #require(Recitations.timing(reciter: "hani-rifai/r1", surah: 18))
        #expect(kahf.map(\.verse).filter { $0 == 94 }.count == 2)
    }

    @Test func anUnknownReciterHasNoTiming() {
        #expect(Recitations.timing(reciter: "nobody/r1", surah: 67) == nil)
    }

    @Test(arguments: [0, -1, 115])
    func aSurahOutsideTheQuranHasNothing(surah: Int) throws {
        let husary = try reciter("mahmoud-husary/r1")
        #expect(Recitations.timing(reciter: husary.id, surah: surah) == nil)
        #expect(!husary.hasVerses(inSurah: surah))
        #expect(husary.length(ofSurah: surah) == 0)
    }

    @Test func audioFilesHaveThreeDigits() throws {
        let husary = try reciter("mahmoud-husary/r1")
        #expect(husary.audioURL(surah: 1).absoluteString == "https://server13.mp3quran.net/husr/001.mp3")
        #expect(husary.audioURL(surah: 114).absoluteString == "https://server13.mp3quran.net/husr/114.mp3")
    }
}

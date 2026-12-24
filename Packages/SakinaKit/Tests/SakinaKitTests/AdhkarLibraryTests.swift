import Foundation
import SakinaKit
import Testing

struct AdhkarLibraryTests {
    private static let bundledSets: [AdhkarSetID] = [.morning, .evening, .afterPrayer]

    private var allSteps: [DhikrStep] {
        Self.bundledSets.flatMap { set in
            let prayers: [SakinaPrayer?] = set == .afterPrayer ? [.fajr] : [nil]
            return prayers.flatMap { AdhkarLibrary.steps(in: set, after: $0) }
        }
    }

    private func tanzilPassages() throws -> [Int: [String]] {
        let url = try #require(Bundle.module.url(
            forResource: "tanzil-passages", withExtension: "txt", subdirectory: "Fixtures"
        ))
        let rows = try String(contentsOf: url, encoding: .utf8)
            .split(separator: "\n")
            .filter { !$0.hasPrefix("#") }
            .map { $0.split(separator: "|", maxSplits: 2).map(String.init) }
        return try Dictionary(grouping: rows) { try #require(Int($0[0])) }.mapValues { $0.map { $0[2] } }
    }

    private func scalars(_ text: some StringProtocol) -> [UInt32] {
        text.unicodeScalars.map(\.value)
    }

    @Test(arguments: [(AdhkarSetID.morning, 26), (.evening, 24)])
    func setsAreComplete(set: AdhkarSetID, steps: Int) {
        #expect(AdhkarLibrary.steps(in: set, after: nil).count == steps)
        #expect(AdhkarLibrary.steps(in: set, after: .dhuhr).count == steps)
    }

    @Test(arguments: [(SakinaPrayer.fajr, 14), (.maghrib, 13), (.dhuhr, 12)])
    func afterPrayerDependsOnThePrayer(prayer: SakinaPrayer, steps: Int) {
        #expect(AdhkarLibrary.steps(in: .afterPrayer, after: prayer).count == steps)
    }

    @Test func afterAnUnknownPrayerTheConditionalStepsAreLeftOut() {
        let steps = AdhkarLibrary.steps(in: .afterPrayer, after: nil)
        #expect(steps.count == 12)
        #expect(steps.allSatisfy { $0.onlyAfter == nil })
    }

    @Test func myAdhkarHaveNoBundledSteps() {
        #expect(AdhkarLibrary.steps(in: .mine, after: .fajr).isEmpty)
    }

    @Test func everyStepHasACountASourceAndAUniqueID() throws {
        for step in allSteps {
            #expect(step.count >= 1, "\(step.id)")
            #expect(!step.text.isEmpty, "\(step.id)")
            let source = try #require(step.source, "\(step.id)")
            #expect(!source.ar.isEmpty && !source.en.isEmpty, "\(step.id)")
        }
        #expect(Set(allSteps.map(\.id)).count == 64)
        #expect(allSteps.count == 64)
    }

    @Test(arguments: ["morning-8-nimah", "evening-8-nimah"])
    func theMawaridSourceHasItsSpace(id: String) throws {
        let source = try #require(allSteps.first { $0.id == id }?.source)
        #expect(source.ar.hasSuffix("وابن حبان \"موارد\" رقم 2361"))
    }

    @Test func splitStepsCarryTheirOwnCounts() {
        let counts = Dictionary(uniqueKeysWithValues: allSteps.map { ($0.id, $0.count) })
        #expect(["ikhlas", "falaq", "nas"].map { counts["morning-3-\($0)"] } == [3, 3, 3])
        #expect(["ikhlas", "falaq", "nas"].map { counts["evening-3-\($0)"] } == [3, 3, 3])
        #expect(["ikhlas", "falaq", "nas"].map { counts["afterPrayer-5-\($0)"] } == [1, 1, 1])
        #expect(["istighfar", "salam"].map { counts["afterPrayer-1-\($0)"] } == [3, 1])
        #expect(["subhanallah", "hamd", "takbir", "tahlil"].map { counts["afterPrayer-4-\($0)"] } == [33, 33, 33, 1])
    }

    @Test func quranPassagesMatchTanzilLetterByLetter() throws {
        let passages = try tanzilPassages()
        let ayatAlKursi = try #require(passages[2]?.first)
        let steps = Dictionary(uniqueKeysWithValues: allSteps.map { ($0.id, $0.text) })
        for (set, kursi, surahs) in [("morning", 2, 3), ("evening", 2, 3), ("afterPrayer", 6, 5)] {
            let kursiLines = try #require(steps["\(set)-\(kursi)-kursi"]).split(separator: "\n")
            #expect(kursiLines.count == 2)
            #expect(scalars(try #require(kursiLines.last)) == scalars(ayatAlKursi))
            for (surah, slug) in [(112, "ikhlas"), (113, "falaq"), (114, "nas")] {
                let text = try #require(steps["\(set)-\(surahs)-\(slug)"])
                let ayahs = try #require(passages[surah])
                #expect(scalars(text) == scalars(ayahs.joined(separator: "\n")), "\(set) \(slug)")
            }
        }
    }

    @Test func onlyTheLongestTextsCountAsLong() {
        let long = allSteps.filter(\.isLong).map(\.id)
        #expect(long == [
            "morning-2-kursi", "morning-4-mulk", "morning-11-afiyah",
            "evening-2-kursi", "evening-4-mulk", "evening-11-afiyah",
            "afterPrayer-6-kursi",
        ])
    }

    @Test(arguments: [("ب", 180, false), ("ب", 181, true), ("بَ ", 180, false), ("a", 181, true), ("،", 400, false)])
    func aTextIsLongAbove180Letters(unit: String, repeats: Int, isLong: Bool) {
        #expect(DhikrStep(id: "x", text: String(repeating: unit, count: repeats), count: 1).isLong == isLong)
    }

    @Test func noTextKeepsEditorialBrackets() {
        for step in allSteps {
            #expect(!step.text.contains { "(){}[]*\r".contains($0) }, "\(step.id)")
        }
    }

    @Test func reminderPhrasesAreShortStepsFromTheSets() {
        let phrases = AdhkarLibrary.reminderPhrases
        #expect(phrases.count == 12)
        #expect(Set(phrases.map(\.text)).count == phrases.count)
        for phrase in phrases {
            #expect(allSteps.contains(phrase))
            let letters = phrase.text.unicodeScalars.filter { $0.properties.generalCategory == .otherLetter }
            #expect(letters.count <= 60, "\(phrase.id)")
        }
    }

    @Test func tasbeehPhrasesAreTheFourAgreedOnes() {
        #expect(AdhkarLibrary.tasbeehPhrases == ["سبحان الله", "الحمد لله", "الله أكبر", "أستغفر الله"])
    }

    @Test(arguments: [(1, 1), (2, 2), (50, 3), (253, 13), (604, 112)])
    func surahOfAPage(page: Int, surah: Int) {
        #expect(QuranPages.surah(onPage: page).number == surah)
    }

    @Test func surahNamesFollowThePage() {
        #expect(QuranPages.surah(onPage: 1).name == LocalizedPair(ar: "الفاتحة", en: "Al-Faatiha"))
        #expect(QuranPages.surah(onPage: 604).name.ar == "الإخلاص")
    }

    @Test(arguments: [(-3, 1), (0, 1), (605, 112)])
    func pagesOutsideTheMushafUseTheNearestPage(page: Int, surah: Int) {
        #expect(QuranPages.surah(onPage: page).number == surah)
    }
}

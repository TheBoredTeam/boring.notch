import Foundation
import SakinaKit
import Testing

@MainActor
final class TasbeehDayTests {
    private let folder = FileManager.default.temporaryDirectory
        .appending(path: "TasbeehDayTests-\(UUID().uuidString)")
    private let clock = WorshipClock(scheduler: nil, timeZone: .gmt)
    private let store: WorshipStore

    init() {
        store = WorshipStore(url: folder.appending(path: "Worship.store"))
    }

    deinit {
        try? FileManager.default.removeItem(at: folder)
    }

    private var today: WorshipDay { clock.day(at: Date(timeIntervalSince1970: 1_800_000_000)) }
    private var tomorrow: WorshipDay { clock.day(at: Date(timeIntervalSince1970: 1_800_086_400)) }

    private func tap(_ times: Int, target: TasbeehTarget = .thirtyThree, on day: WorshipDay? = nil) {
        for _ in 0..<times {
            store.changeTasbeeh(on: day ?? today, target: target) { $0.tap() }
        }
    }

    private func shown(_ target: TasbeehTarget = .thirtyThree, on day: WorshipDay? = nil) -> Tasbeeh {
        store.tasbeeh(on: day ?? today, target: target)
    }

    @Test func aNewDayStartsAtZeroWithTheSavedTarget() {
        #expect(shown(.hundred).target == .hundred)
        #expect(shown(TasbeehTarget.none).target == TasbeehTarget.none)
        tap(40, target: .hundred)
        #expect(shown(.hundred, on: tomorrow).count == 0)
        #expect(shown(.hundred, on: tomorrow).total == 0)
        tap(1, target: .hundred, on: tomorrow)
        #expect(shown(.hundred, on: tomorrow).total == 1)
        #expect(shown(.hundred).count == 40)
    }

    @Test func eachCountAddsToWhatIsStored() {
        tap(1)
        var stored = store.summary(of: today).tasbeeh
        for _ in 0..<5 { stored.tap() }
        store.setTasbeeh(stored, on: today)
        tap(1)
        #expect(shown().count == 7)
        #expect(shown().total == 7)
        stored.reset()
        store.setTasbeeh(stored, on: today)
        tap(1)
        #expect(shown().count == 1)
        #expect(shown().total == 7)
    }

    @Test(arguments: [TasbeehTarget.hundred, .none])
    func aCountUnderAnotherTargetReadsZeroAndKeepsTheTotal(target: TasbeehTarget) {
        tap(20)
        #expect(shown(target).count == 0)
        #expect(shown(target).total == 20)
        #expect(shown(target).target == target)
        #expect(shown().count == 20)
        tap(1, target: target)
        #expect(shown(target).count == 1)
        #expect(shown(target).total == 21)
        #expect(shown().count == 0)
    }

    @Test func choosingATargetAndGoingBackLeavesTheRingEmpty() {
        let first = TasbeehChoice(savedPhrase: AdhkarLibrary.tasbeehPhrases[0], target: .thirtyThree)
        let second = TasbeehChoice(savedPhrase: AdhkarLibrary.tasbeehPhrases[0], target: .hundred)
        tap(20)
        #expect(store.chooseTasbeeh(second, over: first, on: today))
        #expect(shown(.hundred).count == 0)
        #expect(shown().count == 0)
        #expect(store.chooseTasbeeh(first, over: second, on: today))
        #expect(shown().count == 0)
        #expect(shown().total == 20)
    }

    @Test func theSavedTargetDecidesWhereTheRingStartsAgain() {
        tap(40, target: .hundred)
        tap(1, target: .thirtyThree)
        #expect(shown().count == 1)
        #expect(shown().total == 41)
    }

    @Test func choosingAnotherPhraseOrTargetClearsTheRingAndKeepsTheTotal() {
        let old = TasbeehChoice(savedPhrase: AdhkarLibrary.tasbeehPhrases[0], target: .thirtyThree)
        var phrase = old
        phrase.phrase = AdhkarLibrary.tasbeehPhrases[1]
        var target = old
        target.target = .hundred
        for new in [phrase, target] {
            tap(5)
            let total = shown().total
            #expect(store.chooseTasbeeh(new, over: old, on: today))
            #expect(shown().count == 0)
            #expect(shown().total == total)
        }
    }

    @Test func choosingWhatIsAlreadyChosenChangesNothing() {
        let choice = TasbeehChoice(savedPhrase: AdhkarLibrary.tasbeehPhrases[2], target: .hundred)
        tap(5, target: .hundred)
        #expect(!store.chooseTasbeeh(choice, over: choice, on: today))
        #expect(shown(.hundred).count == 5)
    }

    @Test func aPhraseThatIsNotBundledFallsBackToTheFirst() {
        #expect(TasbeehChoice(savedPhrase: "", target: .hundred).phrase == AdhkarLibrary.tasbeehPhrases[0])
        let last = AdhkarLibrary.tasbeehPhrases[3]
        #expect(TasbeehChoice(savedPhrase: last, target: .hundred).phrase == last)
    }

    @Test func countsSurviveReopeningTheStore() {
        tap(34)
        let reopened = WorshipStore(url: folder.appending(path: "Worship.store"))
        #expect(reopened.tasbeeh(on: today, target: .thirtyThree).count == 1)
        #expect(reopened.tasbeeh(on: today, target: .thirtyThree).total == 34)
    }
}

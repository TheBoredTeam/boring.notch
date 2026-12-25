import Foundation
import SakinaKit
import Testing

struct QuranSessionTests {
    private let cairo = QuranItem.station("cairo")
    private let jordan = QuranItem.station("jordan")
    private let mulk = QuranItem.surah(reciter: "mahmoud-husary/r1", number: 67)

    private func playing(_ item: QuranItem) -> QuranSession {
        var session = QuranSession()
        _ = session.choose(item, adhanSounds: false)
        session.engineStarted(attempt: session.attempt)
        return session
    }

    @Test func startsIdle() {
        var session = QuranSession()
        #expect(session.item == nil)
        #expect(session.phase == .idle)
        #expect(session.play(adhanSounds: false) == [])
        #expect(session.stop(at: 5) == [])
        #expect(session.otherMusicStarted(at: 5) == [])
        #expect(session.adhanBegan(at: 5) == [])
        #expect(session.adhanEnded(resume: true) == [])
        #expect(session.phase == .idle)
    }

    @Test func choosingTakesTheSlotAndOpens() {
        var session = QuranSession()
        #expect(session.choose(cairo, adhanSounds: false) == [.takeSlot, .open(cairo, at: 0, attempt: 1)])
        #expect(session.item == cairo)
        #expect(session.phase == .connecting)
        session.engineStarted(attempt: 1)
        #expect(session.phase == .playing)
        #expect(session.play(adhanSounds: false) == [])
    }

    @Test func choosingThePlayingStationStopsIt() {
        var session = playing(cairo)
        #expect(session.choose(cairo, adhanSounds: false) == [.closeStream])
        #expect(session.phase == .stopped)
        #expect(session.choose(cairo, adhanSounds: false) == [.open(cairo, at: 0, attempt: 2)])
    }

    @Test func choosingAnotherItemClosesTheOneBefore() {
        var session = playing(mulk)
        #expect(session.stop(at: 40) == [.pause])
        #expect(session.choose(jordan, adhanSounds: false) == [.closeStream, .open(jordan, at: 0, attempt: 2)])
    }

    @Test func stoppingLiveRadioClosesTheStream() {
        var session = playing(cairo)
        #expect(session.stop(at: 300) == [.closeStream])
        #expect(session.phase == .stopped)
        #expect(session.play(adhanSounds: false) == [.open(cairo, at: 0, attempt: 2)])
    }

    @Test func aSurahResumesWhereItStopped() {
        var session = playing(mulk)
        #expect(session.stop(at: 40) == [.pause])
        #expect(session.phase == .stopped)
        #expect(session.play(adhanSounds: false) == [.resume])
        #expect(session.phase == .playing)
        #expect(session.attempt == 1)
    }

    @Test func aSurahThatIsLostWhilePausedOpensAtItsPlace() {
        var session = playing(mulk)
        _ = session.stop(at: 40)
        #expect(session.engineFailed(attempt: 1, at: 40) == [.closeStream])
        #expect(session.phase == .stopped)
        #expect(session.play(adhanSounds: false) == [.open(mulk, at: 40, attempt: 2)])
    }

    @Test func aLateAnswerFromTheFirstStationIsIgnored() {
        var session = QuranSession()
        _ = session.choose(cairo, adhanSounds: false)
        #expect(session.choose(jordan, adhanSounds: false) == [.closeStream, .open(jordan, at: 0, attempt: 2)])
        let before = session
        session.engineStarted(attempt: 1)
        #expect(session.engineFailed(attempt: 1, at: 0) == [])
        #expect(session.reachedEnd(attempt: 1) == [])
        #expect(session.retryDue(attempt: 1) == [])
        #expect(session == before)
        session.engineStarted(attempt: 2)
        #expect(session.item == jordan)
        #expect(session.phase == .playing)
    }

    @Test func anAnswerFromAClosedStreamIsIgnored() {
        var session = QuranSession()
        _ = session.choose(cairo, adhanSounds: false)
        #expect(session.stop(at: 0) == [.closeStream])
        let before = session
        session.engineStarted(attempt: 1)
        #expect(session.engineFailed(attempt: 1, at: 0) == [])
        #expect(session.reachedEnd(attempt: 1) == [])
        #expect(session == before)
    }

    @Test func retriesThreeTimesThenFails() {
        var session = QuranSession()
        _ = session.choose(cairo, adhanSounds: false)
        for (index, wait) in [3.0, 9, 18].enumerated() {
            let attempt = index + 1
            #expect(session.engineFailed(attempt: attempt, at: 0) == [.closeStream, .retry(after: wait, attempt: attempt)])
            #expect(session.phase == .connecting)
            #expect(session.retryDue(attempt: attempt) == [.open(cairo, at: 0, attempt: attempt + 1)])
            #expect(session.retryDue(attempt: attempt) == [])
        }
        #expect(session.engineFailed(attempt: 4, at: 0) == [.closeStream])
        #expect(session.phase == .failed)
        #expect(session.play(adhanSounds: false) == [.open(cairo, at: 0, attempt: 5)])
        #expect(session.engineFailed(attempt: 5, at: 0) == [.closeStream, .retry(after: 3, attempt: 5)])
    }

    @Test func aStartAloneDoesNotResetTheRetries() {
        var session = QuranSession()
        _ = session.choose(cairo, adhanSounds: false)
        for (index, wait) in [3.0, 9, 18].enumerated() {
            let attempt = index + 1
            session.engineStarted(attempt: attempt)
            #expect(session.engineFailed(attempt: attempt, at: 1) == [.closeStream, .retry(after: wait, attempt: attempt)])
            _ = session.retryDue(attempt: attempt)
        }
        session.engineStarted(attempt: 4)
        #expect(session.engineFailed(attempt: 4, at: 1) == [.closeStream])
        #expect(session.phase == .failed)
    }

    @Test(arguments: [(29.9, 9.0), (30, 3)])
    func thirtySecondsOfPlayingResetTheRetries(played: TimeInterval, wait: TimeInterval) {
        var session = playing(cairo)
        _ = session.engineFailed(attempt: 1, at: 1)
        _ = session.retryDue(attempt: 1)
        session.engineStarted(attempt: 2)
        #expect(session.engineFailed(attempt: 2, at: played) == [.closeStream, .retry(after: wait, attempt: 2)])
    }

    @Test func aSurahCountsWhatItPlayedNotItsPlace() {
        var session = playing(mulk)
        _ = session.engineFailed(attempt: 1, at: 40)
        _ = session.retryDue(attempt: 1)
        session.engineStarted(attempt: 2)
        #expect(session.engineFailed(attempt: 2, at: 41) == [.closeStream, .retry(after: 9, attempt: 2)])
        _ = session.retryDue(attempt: 2)
        session.engineStarted(attempt: 3)
        #expect(session.engineFailed(attempt: 3, at: 71) == [.closeStream, .retry(after: 3, attempt: 3)])
    }

    @Test(arguments: [(101, 9), (131, 3)])
    func aForwardSeekIsNotPlaying(end: TimeInterval, wait: TimeInterval) {
        var session = lostOnce(mulk)
        session.seeked(from: 0.5, to: 100)
        #expect(session.engineFailed(attempt: 2, at: end) == [.closeStream, .retry(after: wait, attempt: 2)])
    }

    @Test func aBackwardSeekKeepsWhatWasPlayed() {
        var session = lostOnce(mulk)
        session.seeked(from: 25, to: 5)
        #expect(session.engineFailed(attempt: 2, at: 11) == [.closeStream, .retry(after: 3, attempt: 2)])
        #expect(session.retryDue(attempt: 2) == [.open(mulk, at: 11, attempt: 3)])
    }

    @Test func aSeekWithoutAStartedStreamChangesNothing() {
        var session = lostOnce(mulk)
        _ = session.engineFailed(attempt: 2, at: 1)
        let before = session
        session.seeked(from: 1, to: 100)
        #expect(session == before)
    }

    private func lostOnce(_ item: QuranItem) -> QuranSession {
        var session = playing(item)
        _ = session.engineFailed(attempt: 1, at: 0)
        _ = session.retryDue(attempt: 1)
        session.engineStarted(attempt: 2)
        return session
    }

    @Test func aStationThatEndsIsALostConnection() {
        var session = playing(cairo)
        #expect(session.reachedEnd(attempt: 1) == [.closeStream, .retry(after: 3, attempt: 1)])
        #expect(session.phase == .connecting)
    }

    @Test func aSurahContinuesFromItsPlaceAfterAFailure() {
        var session = playing(mulk)
        #expect(session.engineFailed(attempt: 1, at: 40) == [.closeStream, .retry(after: 3, attempt: 1)])
        #expect(session.retryDue(attempt: 1) == [.open(mulk, at: 40, attempt: 2)])
        #expect(session.engineFailed(attempt: 2, at: 0) == [.closeStream, .retry(after: 9, attempt: 2)])
        #expect(session.retryDue(attempt: 2) == [.open(mulk, at: 40, attempt: 3)])
        #expect(session.stop(at: 0) == [.closeStream])
        #expect(session.play(adhanSounds: false) == [.open(mulk, at: 40, attempt: 4)])
        session.engineStarted(attempt: 4)
        #expect(session.phase == .playing)
    }

    @Test func aPlaceThatIsNotANumberKeepsTheOneBefore() {
        var session = playing(mulk)
        _ = session.engineFailed(attempt: 1, at: 40)
        _ = session.retryDue(attempt: 1)
        session.engineStarted(attempt: 2)
        _ = session.engineFailed(attempt: 2, at: .nan)
        #expect(session.retryDue(attempt: 2) == [.open(mulk, at: 40, attempt: 3)])
    }

    @Test func stoppingWhileRetryingCancelsTheRetry() {
        var session = playing(cairo)
        _ = session.engineFailed(attempt: 1, at: 0)
        #expect(session.stop(at: 0) == [])
        #expect(session.phase == .stopped)
        #expect(session.retryDue(attempt: 1) == [])
        #expect(session.phase == .stopped)
    }

    @Test func theEndOfASurahReleasesTheSlot() {
        var session = playing(mulk)
        #expect(session.reachedEnd(attempt: 1) == [.closeStream, .releaseSlot])
        #expect(session.phase == .idle)
        #expect(session.item == nil)
        #expect(session.play(adhanSounds: false) == [])
        #expect(session.choose(mulk, adhanSounds: false) == [.takeSlot, .open(mulk, at: 0, attempt: 2)])
    }

    @Test func otherMusicPausesReleasesAndKeepsThePlace() {
        var session = playing(mulk)
        #expect(session.otherMusicStarted(at: 40) == [.pause, .releaseSlot])
        #expect(session.phase == .stopped)
        #expect(session.otherMusicStarted(at: 40) == [])
        var lost = session
        #expect(session.play(adhanSounds: false) == [.takeSlot, .resume])
        #expect(lost.engineFailed(attempt: 1, at: .nan) == [.closeStream])
        #expect(lost.play(adhanSounds: false) == [.takeSlot, .open(mulk, at: 40, attempt: 2)])
    }

    @Test func otherMusicClosesLiveRadioAndCancelsARetry() {
        var session = playing(cairo)
        #expect(session.otherMusicStarted(at: 40) == [.closeStream, .releaseSlot])
        #expect(session.play(adhanSounds: false) == [.takeSlot, .open(cairo, at: 0, attempt: 2)])
        _ = session.engineFailed(attempt: 2, at: 0)
        #expect(session.otherMusicStarted(at: 0) == [.releaseSlot])
        #expect(session.retryDue(attempt: 2) == [])
    }

    @Test func choosingDuringTheAdhanTakesTheSlotWithoutOpening() {
        var session = QuranSession()
        #expect(session.choose(cairo, adhanSounds: true) == [.takeSlot])
        #expect(session.item == cairo)
        #expect(session.phase == .connecting)
        #expect(session.choose(mulk, adhanSounds: true) == [])
        #expect(session.adhanEnded(resume: true) == [.open(mulk, at: 0, attempt: 1)])
    }

    @Test func playDuringTheAdhanOpensNothingUntilItEnds() {
        var session = playing(cairo)
        _ = session.stop(at: 0)
        #expect(session.adhanBegan(at: 0) == [])
        #expect(session.play(adhanSounds: true) == [])
        #expect(session.phase == .connecting)
        var cancelled = session
        #expect(session.adhanEnded(resume: true) == [.open(cairo, at: 0, attempt: 2)])
        #expect(cancelled.stop(at: 0) == [])
        #expect(cancelled.phase == .stopped)
        #expect(cancelled.adhanEnded(resume: true) == [])
        #expect(cancelled.phase == .stopped)
    }

    @Test func theAdhanIsRememberedWhenACallerForgetsIt() {
        var session = playing(cairo)
        _ = session.stop(at: 0)
        _ = session.adhanBegan(at: 0)
        #expect(session.play(adhanSounds: false) == [])
        #expect(session.choose(jordan, adhanSounds: false) == [])
        #expect(session.adhanEnded(resume: true) == [.open(jordan, at: 0, attempt: 2)])
    }

    @Test func theAdhanPausesASurahAndBringsItBack() {
        var session = playing(mulk)
        #expect(session.adhanBegan(at: 40) == [.pause])
        #expect(session.phase == .connecting)
        #expect(session.adhanBegan(at: 40) == [])
        var lost = session
        #expect(session.adhanEnded(resume: true) == [.resume])
        #expect(session.phase == .playing)
        #expect(lost.engineFailed(attempt: 1, at: 40) == [.closeStream])
        #expect(lost.adhanEnded(resume: true) == [.open(mulk, at: 40, attempt: 2)])
    }

    @Test func theAdhanClosesLiveRadioAndOpensItAgain() {
        var session = playing(cairo)
        #expect(session.adhanBegan(at: 300) == [.closeStream])
        #expect(session.adhanEnded(resume: true) == [.open(cairo, at: 0, attempt: 2)])
    }

    @Test func theAdhanWhileConnectingOpensTheSurahAtItsPlace() {
        var session = playing(mulk)
        _ = session.engineFailed(attempt: 1, at: 40)
        _ = session.retryDue(attempt: 1)
        #expect(session.adhanBegan(at: 0) == [.closeStream])
        session.engineStarted(attempt: 2)
        #expect(session.phase == .connecting)
        #expect(session.adhanEnded(resume: true) == [.open(mulk, at: 40, attempt: 3)])
    }

    @Test func theAdhanBetweenTwoRetriesCancelsTheRetry() {
        var session = playing(cairo)
        _ = session.engineFailed(attempt: 1, at: 0)
        #expect(session.adhanBegan(at: 0) == [])
        #expect(session.retryDue(attempt: 1) == [])
        #expect(session.adhanEnded(resume: true) == [.open(cairo, at: 0, attempt: 2)])
        #expect(session.retryDue(attempt: 1) == [])
        #expect(session.engineFailed(attempt: 2, at: 0) == [.closeStream, .retry(after: 3, attempt: 2)])
    }

    @Test func anAdhanThatBringsNothingBackLeavesItStopped() {
        var session = playing(mulk)
        _ = session.adhanBegan(at: 40)
        #expect(session.adhanEnded(resume: false) == [])
        #expect(session.phase == .stopped)
        #expect(session.adhanEnded(resume: true) == [])
        #expect(session.play(adhanSounds: false) == [.resume])
    }

    @Test func otherMusicDuringTheAdhanCancelsTheReturn() {
        var session = playing(mulk)
        _ = session.adhanBegan(at: 40)
        #expect(session.otherMusicStarted(at: 40) == [.releaseSlot])
        #expect(session.adhanEnded(resume: true) == [])
        #expect(session.phase == .stopped)
    }

    @Test func waitingToRetryIsConnecting() {
        var session = playing(cairo)
        _ = session.engineFailed(attempt: 1, at: 0)
        #expect(session.phase == .connecting)
        #expect(session.play(adhanSounds: false) == [])
        #expect(session.choose(cairo, adhanSounds: false) == [])
        #expect(session.phase == .stopped)
    }

    @Test func everyShortSequenceKeepsTheRules() {
        #expect(violation(from: Walk(), depth: 4) == nil)
    }

    @Test(arguments: [
        (Call.retrying(1), QuranSession.Phase.connecting),
        (Call.retrying(2), .connecting),
        (Call.retrying(3), .connecting),
        (Call.retrying(3) + [.retryDue, .failed], .failed),
        ([.chooseSurah, .started, .stop], .stopped),
        ([.chooseSurah, .started, .adhanBegan], .connecting),
        ([.chooseSurah, .started, .otherMusic], .stopped),
        ([.chooseCairoInAdhan], .connecting),
        ([.chooseCairo, .stop, .playInAdhan], .connecting),
    ])
    private func everySequenceFromARareStateKeepsTheRules(calls: [Call], phase: QuranSession.Phase) {
        var walk = Walk()
        for call in calls {
            #expect(walk.perform(call, adhanSounds: walk.adhan) == nil)
        }
        #expect(walk.phase == phase)
        #expect(violation(from: walk, depth: 3) == nil)
    }

    @Test(arguments: UInt64(1)...20)
    func longSequencesKeepTheRules(seed: UInt64) {
        var generator = Seeded(state: seed)
        for _ in 0..<50 {
            var walk = Walk()
            for _ in 0..<60 {
                let call = Call.allCases.randomElement(using: &generator)!
                let adhanSounds = walk.adhan && Bool.random(using: &generator)
                if let violation = walk.perform(call, adhanSounds: adhanSounds) {
                    Issue.record("\(violation)")
                    return
                }
            }
        }
    }

    private func violation(from walk: Walk, depth: Int) -> String? {
        guard depth > 0 else { return nil }
        for call in Call.allCases {
            var next = walk
            if let violation = next.perform(call, adhanSounds: next.adhan) ?? violation(from: next, depth: depth - 1) {
                return violation
            }
        }
        return nil
    }
}

private enum Call: CaseIterable {
    case chooseCairo, chooseJordan, chooseSurah, play, stop, otherMusic
    case chooseCairoInAdhan, playInAdhan
    case adhanBegan, adhanEndedResuming, adhanEndedQuietly
    case started, failed, retryDue, reachedEnd
    case lateStarted, lateFailed, lateRetryDue, lateReachedEnd

    static func retrying(_ times: Int) -> [Call] {
        [.chooseCairo, .failed] + Array(repeating: [.retryDue, .failed], count: times - 1).joined()
    }
}

private struct Walk {
    private enum Stream { case closed, running, paused }

    private(set) var adhan = false
    private(set) var calls: [Call] = []
    private var session = QuranSession()
    private var stream = Stream.closed
    private var hasSlot = false
    private var mayStart = false
    private var lastAttempt = 0

    mutating func perform(_ call: Call, adhanSounds: Bool) -> String? {
        calls.append(call)
        let before = session
        let wasActive = isActive
        let current = session.attempt
        let effects: [QuranSession.Effect]
        switch call {
        case .chooseCairo: effects = session.choose(.station("cairo"), adhanSounds: adhanSounds)
        case .chooseJordan: effects = session.choose(.station("jordan"), adhanSounds: adhanSounds)
        case .chooseSurah: effects = session.choose(.surah(reciter: "r", number: 67), adhanSounds: adhanSounds)
        case .play: effects = session.play(adhanSounds: adhanSounds)
        case .chooseCairoInAdhan:
            adhan = true
            effects = session.choose(.station("cairo"), adhanSounds: true)
        case .playInAdhan:
            if !wasActive, session.item != nil { adhan = true }
            effects = session.play(adhanSounds: true)
        case .stop: effects = session.stop(at: 40)
        case .otherMusic: effects = session.otherMusicStarted(at: 40)
        case .adhanBegan:
            adhan = true
            effects = session.adhanBegan(at: 40)
        case .adhanEndedResuming, .adhanEndedQuietly:
            if call == .adhanEndedQuietly, adhan { mayStart = false }
            adhan = false
            effects = session.adhanEnded(resume: call == .adhanEndedResuming)
        case .started:
            session.engineStarted(attempt: current)
            effects = []
        case .failed: effects = session.engineFailed(attempt: current, at: 40)
        case .retryDue: effects = session.retryDue(attempt: current)
        case .reachedEnd: effects = session.reachedEnd(attempt: current)
        case .lateStarted:
            session.engineStarted(attempt: current - 1)
            effects = []
        case .lateFailed: effects = session.engineFailed(attempt: current - 1, at: 40)
        case .lateRetryDue: effects = session.retryDue(attempt: current - 1)
        case .lateReachedEnd: effects = session.reachedEnd(attempt: current - 1)
        }

        switch call {
        case .chooseCairo, .chooseJordan, .chooseSurah, .chooseCairoInAdhan: mayStart = isActive
        case .play where !wasActive, .playInAdhan where !wasActive: mayStart = isActive
        case .stop, .otherMusic: mayStart = false
        case .lateStarted, .lateFailed, .lateRetryDue, .lateReachedEnd:
            if session != before || !effects.isEmpty { return broken("a late answer had an effect") }
        default: break
        }

        for effect in effects {
            if let problem = apply(effect) { return broken(problem) }
        }
        if session.phase == .failed { mayStart = false }
        return stateProblem.map(broken)
    }

    var phase: QuranSession.Phase {
        session.phase
    }

    private var isActive: Bool {
        session.phase == .connecting || session.phase == .playing
    }

    private var stateProblem: String? {
        if adhan, stream == .running { return "sound during the adhan" }
        if stream == .running, !isActive { return "sound while \(session.phase)" }
        if session.phase == .playing, stream != .running { return "playing without sound" }
        if isActive, !hasSlot { return "active without the slot" }
        if isActive, !mayStart { return "active without being asked" }
        if (session.item == nil) != (session.phase == .idle) { return "idle and item disagree" }
        return nil
    }

    private mutating func apply(_ effect: QuranSession.Effect) -> String? {
        switch effect {
        case .open(let item, let place, let attempt):
            if adhan { return "opened during the adhan" }
            if stream != .closed { return "opened a second stream" }
            if !hasSlot { return "opened without the slot" }
            if !mayStart { return "opened without being asked" }
            if attempt <= lastAttempt || attempt != session.attempt { return "attempt did not grow" }
            if item != session.item { return "opened another item" }
            if case .station = item, place != 0 { return "opened live radio at a place" }
            lastAttempt = attempt
            stream = .running
        case .resume:
            if adhan { return "resumed during the adhan" }
            if stream != .paused { return "resumed what was not paused" }
            if !mayStart { return "resumed without being asked" }
            stream = .running
        case .pause:
            if stream != .running { return "paused what was not running" }
            stream = .paused
        case .closeStream:
            if stream == .closed { return "closed a closed stream" }
            stream = .closed
        case .takeSlot:
            if hasSlot { return "took the slot twice" }
            hasSlot = true
        case .releaseSlot:
            if !hasSlot { return "released a slot it did not have" }
            hasSlot = false
        case .retry(_, let attempt):
            if adhan || !mayStart || stream != .closed { return "retry planned at the wrong time" }
            if attempt != session.attempt { return "retry for another attempt" }
        }
        return nil
    }

    private func broken(_ problem: String) -> String {
        "\(problem) after \(calls.map { "\($0)" })"
    }
}

private struct Seeded: RandomNumberGenerator {
    var state: UInt64

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var value = state
        value = (value ^ (value >> 30)) &* 0xBF58_476D_1CE4_E5B9
        value = (value ^ (value >> 27)) &* 0x94D0_49BB_1331_11EB
        return value ^ (value >> 31)
    }
}

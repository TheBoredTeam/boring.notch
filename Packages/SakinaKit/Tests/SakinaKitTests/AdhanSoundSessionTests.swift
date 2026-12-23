import Foundation
import SakinaKit
import Testing

struct AdhanSoundSessionTests {
    private let start = Date(timeIntervalSince1970: 0)

    private func seconds(_ value: TimeInterval) -> Date {
        start.addingTimeInterval(value)
    }

    @Test(arguments: [AdhanSoundSession.Sound.test, .adhan])
    func pausesAndResumesPlayingMusic(sound: AdhanSoundSession.Sound) {
        var session = AdhanSoundSession()
        #expect(session.start(sound, musicIsPlaying: true, at: start) == true)
        #expect(session.sound == sound)
        session.playbackChanged(isPlaying: false)
        #expect(session.end(resumesPlayback: true, playerHasQuit: false, at: seconds(80)) == true)
        #expect(session.sound == nil)
    }

    @Test(arguments: [AdhanSoundSession.Sound.test, .adhan])
    func leavesPausedMusicAlone(sound: AdhanSoundSession.Sound) {
        var session = AdhanSoundSession()
        #expect(session.start(sound, musicIsPlaying: false, at: start) == false)
        #expect(session.end(resumesPlayback: true, playerHasQuit: false, at: seconds(80)) == false)
    }

    @Test func leavesMusicTheUserRestartedAlone() {
        var session = AdhanSoundSession()
        #expect(session.start(.test, musicIsPlaying: true, at: start) == true)
        session.playbackChanged(isPlaying: false)
        session.playbackChanged(isPlaying: true)
        #expect(session.end(resumesPlayback: true, playerHasQuit: false, at: seconds(80)) == false)
    }

    @Test func doesNotRelaunchAPlayerThatQuit() {
        var session = AdhanSoundSession()
        #expect(session.start(.test, musicIsPlaying: true, at: start) == true)
        session.playbackChanged(isPlaying: false)
        #expect(session.end(resumesPlayback: true, playerHasQuit: true, at: seconds(80)) == false)
    }

    @Test func leavesMusicPausedWhenEndedBySleep() {
        var session = AdhanSoundSession()
        #expect(session.start(.test, musicIsPlaying: true, at: start) == true)
        session.playbackChanged(isPlaying: false)
        #expect(session.end(resumesPlayback: false, playerHasQuit: false, at: seconds(5)) == false)
        #expect(session.sound == nil)
        #expect(session.start(.adhan, musicIsPlaying: false, at: seconds(6)) == false)
        #expect(session.end(resumesPlayback: true, playerHasQuit: false, at: seconds(92)) == false)
    }

    @Test func resumesOnceAfterAnAdhanThatInterruptedATest() {
        var session = AdhanSoundSession()
        #expect(session.start(.test, musicIsPlaying: true, at: start) == true)
        session.playbackChanged(isPlaying: false)
        #expect(session.start(.adhan, musicIsPlaying: false, at: seconds(10)) == false)
        #expect(session.sound == .adhan)
        #expect(session.end(resumesPlayback: true, playerHasQuit: false, at: seconds(96)) == true)
        #expect(session.end(resumesPlayback: true, playerHasQuit: false, at: seconds(96)) == false)
    }

    @Test func resumesAfterAnAdhanThatCameBeforeThePauseTookEffect() {
        var session = AdhanSoundSession()
        #expect(session.start(.test, musicIsPlaying: true, at: start) == true)
        #expect(session.start(.adhan, musicIsPlaying: true, at: seconds(0.1)) == true)
        session.playbackChanged(isPlaying: false)
        #expect(session.end(resumesPlayback: true, playerHasQuit: false, at: seconds(86)) == true)
    }

    @Test(arguments: [true, false])
    func adhanPausesMusicStartedDuringATest(wasPlaying: Bool) {
        var session = AdhanSoundSession()
        #expect(session.start(.test, musicIsPlaying: wasPlaying, at: start) == wasPlaying)
        session.playbackChanged(isPlaying: false)
        session.playbackChanged(isPlaying: true)
        #expect(session.start(.adhan, musicIsPlaying: true, at: seconds(10)) == true)
        session.playbackChanged(isPlaying: false)
        #expect(session.end(resumesPlayback: true, playerHasQuit: false, at: seconds(96)) == true)
    }

    @Test(arguments: [AdhanSoundSession.Sound.test, .adhan])
    func testNeverReplacesASound(playing: AdhanSoundSession.Sound) {
        var session = AdhanSoundSession()
        #expect(session.start(playing, musicIsPlaying: true, at: start) == true)
        session.playbackChanged(isPlaying: false)
        #expect(session.start(.test, musicIsPlaying: true, at: seconds(5)) == false)
        #expect(session.sound == playing)
        #expect(session.end(resumesPlayback: true, playerHasQuit: false, at: seconds(86)) == true)
    }

    @Test func pausesAgainWhileMusicIsStillResuming() {
        var session = AdhanSoundSession()
        #expect(session.start(.test, musicIsPlaying: true, at: start) == true)
        session.playbackChanged(isPlaying: false)
        #expect(session.end(resumesPlayback: true, playerHasQuit: false, at: seconds(5)) == true)
        #expect(session.start(.test, musicIsPlaying: false, at: seconds(5.3)) == true)
        session.playbackChanged(isPlaying: true)
        session.playbackChanged(isPlaying: false)
        #expect(session.end(resumesPlayback: true, playerHasQuit: false, at: seconds(20)) == true)
    }

    @Test func leavesMusicPausedLongAfterItResumed() {
        var session = AdhanSoundSession()
        #expect(session.start(.test, musicIsPlaying: true, at: start) == true)
        #expect(session.end(resumesPlayback: true, playerHasQuit: false, at: seconds(5)) == true)
        #expect(session.start(.adhan, musicIsPlaying: false, at: seconds(60)) == false)
        #expect(session.end(resumesPlayback: true, playerHasQuit: false, at: seconds(146)) == false)
    }
}

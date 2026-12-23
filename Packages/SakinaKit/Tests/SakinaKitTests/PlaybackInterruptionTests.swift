import SakinaKit
import Testing

struct PlaybackInterruptionTests {
    @Test(arguments: [
        (true, [], true),
        (true, [true], true),
        (true, [true, false], true),
        (true, [false, true], false),
        (true, [false, true, false], false),
        (false, [], false),
        (false, [false], false),
        (false, [true], false),
        (false, [true, false], false),
    ])
    func resumesOnlyWhatItPaused(wasPlaying: Bool, changes: [Bool], resumes: Bool) {
        var interruption = PlaybackInterruption(wasPlaying: wasPlaying)
        for isPlaying in changes {
            interruption.playbackChanged(isPlaying: isPlaying)
        }
        #expect(interruption.shouldResume(playerHasQuit: false) == resumes)
    }

    @Test func doesNotRelaunchAPlayerThatQuit() {
        var interruption = PlaybackInterruption(wasPlaying: true)
        interruption.playbackChanged(isPlaying: false)
        #expect(!interruption.shouldResume(playerHasQuit: true))
    }
}

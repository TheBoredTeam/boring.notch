import SakinaKit
import Testing

struct PlaybackHandoverTests {
    private let own = "app.sakina"
    private let spotify = "com.spotify.client"

    private func handover(sourceIsPlaying: Bool) -> PlaybackHandover {
        var handover = PlaybackHandover(ownBundleID: own)
        handover.tookSlot(sourceIsPlaying: sourceIsPlaying)
        return handover
    }

    @Test func thePausedSourceStillReportingPlayingIsNotOtherMusic() {
        var handover = handover(sourceIsPlaying: true)
        #expect(handover.sourceReported(bundleID: spotify, isPlaying: true) == false)
        #expect(handover.sourceReported(bundleID: spotify, isPlaying: true) == false)
        #expect(handover.sourceReported(bundleID: spotify, isPlaying: false) == false)
    }

    @Test func playingAfterAPauseIsOtherMusic() {
        var handover = handover(sourceIsPlaying: true)
        #expect(handover.sourceReported(bundleID: spotify, isPlaying: false) == false)
        #expect(handover.sourceReported(bundleID: spotify, isPlaying: true) == true)
        #expect(handover.sourceReported(bundleID: spotify, isPlaying: true) == false)
    }

    @Test func playingWhenTheSourceWasQuietIsOtherMusic() {
        var handover = handover(sourceIsPlaying: false)
        #expect(handover.sourceReported(bundleID: spotify, isPlaying: true) == true)
    }

    @Test func ownReportsCountAsTheSourceBeingQuiet() {
        var handover = handover(sourceIsPlaying: true)
        #expect(handover.sourceReported(bundleID: own, isPlaying: true) == false)
        #expect(handover.sourceReported(bundleID: own, isPlaying: false) == false)
        #expect(handover.sourceReported(bundleID: spotify, isPlaying: true) == true)
    }

    @Test func theFirstReportOfANewSourceIsNotOtherMusic() {
        var handover = handover(sourceIsPlaying: false)
        handover.sourceChanged(isRunning: true)
        #expect(handover.awaitsFirstReport)
        #expect(handover.sourceReported(bundleID: spotify, isPlaying: true) == false)
        #expect(!handover.awaitsFirstReport)
        #expect(handover.sourceReported(bundleID: spotify, isPlaying: false) == false)
        #expect(handover.sourceReported(bundleID: spotify, isPlaying: true) == true)
    }

    @Test(arguments: [true, false])
    func aNewSourceThatWasQuietIsOtherMusicWhenItPlays(isRunning: Bool) {
        var handover = handover(sourceIsPlaying: true)
        handover.sourceChanged(isRunning: isRunning)
        if isRunning {
            #expect(handover.sourceReported(bundleID: spotify, isPlaying: false) == false)
        }
        #expect(handover.sourceReported(bundleID: spotify, isPlaying: true) == true)
    }

    @Test func takingTheSlotAgainStartsOver() {
        var handover = handover(sourceIsPlaying: false)
        #expect(handover.sourceReported(bundleID: spotify, isPlaying: true) == true)
        handover.tookSlot(sourceIsPlaying: true)
        #expect(handover.sourceReported(bundleID: spotify, isPlaying: true) == false)
        #expect(handover.sourceReported(bundleID: spotify, isPlaying: false) == false)
        #expect(handover.sourceReported(bundleID: spotify, isPlaying: true) == true)
    }
}

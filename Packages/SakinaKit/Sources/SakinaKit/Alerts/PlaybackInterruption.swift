public struct PlaybackInterruption: Sendable {
    private var wasPlaying: Bool
    private var hasPaused = false
    private var wasRestartedByUser = false
    private var startsSakina = false

    public init(wasPlaying: Bool) {
        self.wasPlaying = wasPlaying
    }

    var isWaitingForSakina: Bool {
        startsSakina && !wasRestartedByUser
    }

    public func shouldResume(playerHasQuit: Bool) -> Bool {
        wasPlaying && !wasRestartedByUser && (startsSakina || !playerHasQuit)
    }

    public mutating func playbackChanged(isPlaying: Bool) {
        if !isPlaying {
            hasPaused = true
        } else if hasPaused {
            wasRestartedByUser = true
        }
    }

    public mutating func stoppedByUser() {
        wasPlaying = false
        startsSakina = false
    }

    public mutating func startAfterwards() {
        wasPlaying = true
        wasRestartedByUser = false
        startsSakina = true
    }
}

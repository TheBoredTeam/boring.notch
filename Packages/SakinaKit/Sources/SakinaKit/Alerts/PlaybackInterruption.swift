public struct PlaybackInterruption: Sendable {
    private let wasPlaying: Bool
    private var hasPaused = false
    private var wasRestartedByUser = false

    public init(wasPlaying: Bool) {
        self.wasPlaying = wasPlaying
    }

    public func shouldResume(playerHasQuit: Bool) -> Bool {
        wasPlaying && !wasRestartedByUser && !playerHasQuit
    }

    public mutating func playbackChanged(isPlaying: Bool) {
        if !isPlaying {
            hasPaused = true
        } else if hasPaused {
            wasRestartedByUser = true
        }
    }
}

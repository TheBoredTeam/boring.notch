import Foundation

public struct AdhanSoundSession: Sendable {
    public enum Sound: Sendable {
        case test, adhan
    }

    private static let resumeDelay: TimeInterval = 2

    public private(set) var sound: Sound?
    private var interruption: PlaybackInterruption?
    private var resumedAt: Date?

    public init() {}

    public mutating func start(_ newSound: Sound, musicIsPlaying: Bool, at now: Date) -> Bool {
        guard newSound == .adhan || sound == nil else { return false }
        sound = newSound
        let shouldPause = musicIsPlaying || isResuming(at: now)
        resumedAt = nil
        if shouldPause || interruption == nil {
            let startsSakina = interruption?.isWaitingForSakina == true
            interruption = PlaybackInterruption(wasPlaying: shouldPause)
            if startsSakina { interruption?.startAfterwards() }
        }
        return shouldPause
    }

    public mutating func playbackChanged(isPlaying: Bool) {
        interruption?.playbackChanged(isPlaying: isPlaying)
    }

    public mutating func stoppedByUser() {
        interruption?.stoppedByUser()
        resumedAt = nil
    }

    public mutating func startAfterwards() {
        interruption?.startAfterwards()
    }

    public mutating func end(resumesPlayback: Bool, playerHasQuit: Bool, at now: Date) -> Bool {
        let resumes = resumesPlayback && interruption?.shouldResume(playerHasQuit: playerHasQuit) == true
        sound = nil
        interruption = nil
        resumedAt = resumes ? now : nil
        return resumes
    }

    private func isResuming(at now: Date) -> Bool {
        guard let resumedAt else { return false }
        return (0..<Self.resumeDelay).contains(now.timeIntervalSince(resumedAt))
    }
}

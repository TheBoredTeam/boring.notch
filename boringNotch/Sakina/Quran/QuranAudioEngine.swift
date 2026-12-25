import AVFoundation
import SakinaKit

@MainActor
protocol QuranAudioEngine: AnyObject {
    var place: TimeInterval { get }
    var length: TimeInterval? { get }
    var onStarted: (() -> Void)? { get set }
    var onStalled: (() -> Void)? { get set }
    var onPaused: (() -> Void)? { get set }
    var onEnded: (() -> Void)? { get set }
    var onFailed: (() -> Void)? { get set }

    func open(_ url: URL, at place: TimeInterval)
    func pause()
    func resume()
    func close()
    func seek(to place: TimeInterval)
    func setVolume(_ volume: Float)
}

@MainActor
final class AVPlayerEngine: QuranAudioEngine {
    private static let longestWait: Duration = .seconds(15)
    private static let pauseCheckDelay: Duration = .milliseconds(300)

    var onStarted: (() -> Void)?
    var onStalled: (() -> Void)?
    var onPaused: (() -> Void)?
    var onEnded: (() -> Void)?
    var onFailed: (() -> Void)?

    private let isMuted: Bool
    private var player: AVPlayer?
    private var changes: [NSKeyValueObservation] = []
    private var notices: [any NSObjectProtocol] = []
    private var waitTask: Task<Void, Never>?
    private var pauseTask: Task<Void, Never>?
    private var isWanted = false
    private var pendingPlace: TimeInterval?
    private var volume: Float = 1
    private var opening = 0
    private var seeks = 0

    init(isMuted: Bool = false) {
        self.isMuted = isMuted
    }

    var place: TimeInterval {
        pendingPlace ?? player?.currentTime().seconds ?? 0
    }

    var length: TimeInterval? {
        guard let seconds = player?.currentItem?.duration.seconds, seconds.isFinite, seconds > 0 else { return nil }
        return seconds
    }

    func open(_ url: URL, at place: TimeInterval) {
        close()
        let item = AVPlayerItem(url: url)
        item.preferredMaximumResolution = CGSize(width: 1, height: 1)
        let player = AVPlayer(playerItem: item)
        player.allowsExternalPlayback = false
        player.preventsDisplaySleepDuringVideoPlayback = false
        player.isMuted = isMuted
        player.volume = volume
        self.player = player
        observe(player, item)
        if place > 0 { seek(to: place) }
        isWanted = true
        player.play()
        limitWaiting()
    }

    func pause() {
        stopWanting()
        player?.pause()
    }

    func resume() {
        guard let player else { return }
        isWanted = true
        player.play()
        if player.timeControlStatus != .playing { limitWaiting() }
    }

    func close() {
        opening += 1
        seeks += 1
        stopWanting()
        changes = []
        notices.forEach(NotificationCenter.default.removeObserver)
        notices = []
        pendingPlace = nil
        player?.pause()
        player?.replaceCurrentItem(with: nil)
        player = nil
    }

    func seek(to place: TimeInterval) {
        guard let player else { return }
        seeks += 1
        let seek = seeks
        pendingPlace = place
        player.seek(to: StreamTime.time(of: place), toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] _ in
            Task { @MainActor in
                guard let self, seek == self.seeks else { return }
                self.pendingPlace = nil
                if self.player?.timeControlStatus == .playing { self.onStarted?() }
            }
        }
    }

    func setVolume(_ volume: Float) {
        self.volume = volume
        player?.volume = volume
    }

    private func observe(_ player: AVPlayer, _ item: AVPlayerItem) {
        changes = [
            player.observe(\.timeControlStatus, changeHandler: whileOpen { $0.controlChanged() }),
            item.observe(\.status, changeHandler: whileOpen { $0.itemChanged() }),
            item.observe(\.tracks, changeHandler: whileOpen { $0.turnVideoOff() }),
        ]
        notices = [
            notice(AVPlayerItem.didPlayToEndTimeNotification, of: item) { $0.end() },
            notice(AVPlayerItem.failedToPlayToEndTimeNotification, of: item) { $0.fail() },
        ]
    }

    private func notice(
        _ name: Notification.Name, of item: AVPlayerItem, _ action: @escaping @MainActor @Sendable (AVPlayerEngine) -> Void
    ) -> any NSObjectProtocol {
        let answer: @Sendable (AVPlayerItem, Void) -> Void = whileOpen(action)
        return NotificationCenter.default.addObserver(forName: name, object: item, queue: .main) { [weak item] _ in
            if let item { answer(item, ()) }
        }
    }

    private func whileOpen<Source, Change>(
        _ action: @escaping @MainActor @Sendable (AVPlayerEngine) -> Void
    ) -> @Sendable (Source, Change) -> Void {
        let opening = opening
        return { [weak self] _, _ in
            Task { @MainActor in
                guard let self, self.opening == opening else { return }
                action(self)
            }
        }
    }

    private func controlChanged() {
        switch player?.timeControlStatus {
        case .playing:
            stopWaiting()
            pauseTask?.cancel()
            onStarted?()
        case .waitingToPlayAtSpecifiedRate:
            limitWaiting()
            pauseTask?.cancel()
            onStalled?()
        default:
            stopWaiting()
            if isWanted { checkPause() }
        }
    }

    private func checkPause() {
        pauseTask?.cancel()
        pauseTask = Task { [weak self] in
            try? await Task.sleep(for: Self.pauseCheckDelay)
            guard !Task.isCancelled, let self else { return }
            self.isWanted = false
            self.onPaused?()
        }
    }

    private func turnVideoOff() {
        for track in player?.currentItem?.tracks ?? [] where track.assetTrack?.mediaType == .video && track.isEnabled {
            track.isEnabled = false
        }
    }

    private func itemChanged() {
        if player?.currentItem?.status == .failed { fail() }
    }

    private func limitWaiting() {
        guard waitTask == nil else { return }
        waitTask = Task { [weak self] in
            try? await Task.sleep(for: Self.longestWait)
            guard !Task.isCancelled else { return }
            self?.fail()
        }
    }

    private func stopWaiting() {
        waitTask?.cancel()
        waitTask = nil
    }

    private func stopWanting() {
        isWanted = false
        pauseTask?.cancel()
        stopWaiting()
    }

    private func end() {
        stopWanting()
        onEnded?()
    }

    private func fail() {
        stopWanting()
        onFailed?()
    }
}

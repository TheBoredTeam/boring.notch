import AppKit
import MediaPlayer

enum MediaCommand: Equatable, Sendable {
    case play, pause, toggle, next, previous, seek(TimeInterval)
}

@MainActor
protocol MediaKeys: AnyObject {
    var onCommand: ((MediaCommand) -> Void)? { get set }

    func show(_ state: PlaybackState)
    func clear()
}

@MainActor
final class SystemMediaKeys: MediaKeys {
    var onCommand: ((MediaCommand) -> Void)?

    private var targets: [(command: MPRemoteCommand, target: Any)] = []
    private var artwork: (data: Data, image: MPMediaItemArtwork)?

    func show(_ state: PlaybackState) {
        if targets.isEmpty { listen() }
        MPRemoteCommandCenter.shared().changePlaybackPositionCommand.isEnabled = !state.isLive
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: state.title,
            MPMediaItemPropertyArtist: state.artist,
            MPNowPlayingInfoPropertyMediaType: MPNowPlayingInfoMediaType.audio.rawValue,
            MPNowPlayingInfoPropertyIsLiveStream: state.isLive,
            MPNowPlayingInfoPropertyPlaybackRate: state.isPlaying ? state.playbackRate : 0,
        ]
        if !state.isLive {
            info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = state.currentTime
            info[MPMediaItemPropertyPlaybackDuration] = state.duration
        }
        info[MPMediaItemPropertyArtwork] = state.artwork.flatMap(image)
        let center = MPNowPlayingInfoCenter.default()
        center.nowPlayingInfo = info
        center.playbackState = state.isPlaying || state.isConnecting ? .playing : .paused
    }

    func clear() {
        guard !targets.isEmpty else { return }
        for (command, target) in targets {
            command.removeTarget(target)
        }
        targets = []
        let center = MPNowPlayingInfoCenter.default()
        center.nowPlayingInfo = nil
        center.playbackState = .stopped
    }

    private func listen() {
        let center = MPRemoteCommandCenter.shared()
        listen(to: center.playCommand) { _ in .play }
        listen(to: center.pauseCommand) { _ in .pause }
        listen(to: center.stopCommand) { _ in .pause }
        listen(to: center.togglePlayPauseCommand) { _ in .toggle }
        listen(to: center.nextTrackCommand) { _ in .next }
        listen(to: center.previousTrackCommand) { _ in .previous }
        listen(to: center.changePlaybackPositionCommand) { event in
            (event as? MPChangePlaybackPositionCommandEvent).map { .seek($0.positionTime) }
        }
    }

    private func listen(
        to command: MPRemoteCommand, _ translate: @escaping @Sendable (MPRemoteCommandEvent) -> MediaCommand?
    ) {
        let target = command.addTarget { @Sendable [weak self] event in
            guard let command = translate(event) else { return .commandFailed }
            Task { @MainActor in
                self?.onCommand?(command)
            }
            return .success
        }
        targets.append((command, target))
    }

    private func image(of data: Data) -> MPMediaItemArtwork? {
        if let artwork, artwork.data == data { return artwork.image }
        guard let picture = NSImage(data: data) else { return nil }
        let image = MPMediaItemArtwork(boundsSize: picture.size) { @Sendable _ in picture }
        artwork = (data, image)
        return image
    }
}

//
//  SpotifyController.swift
//  boringNotch
//
//  Created by Alexander on 2025-03-29.
//

import Foundation
import Combine
import Defaults
import SwiftUI

@MainActor
final class SpotifyController: MediaControllerProtocol {
    // MARK: - Properties
    @Published private var playbackState: PlaybackState = PlaybackState(
        bundleIdentifier: MediaAppBundleID.spotify
    )

    var playbackStatePublisher: AnyPublisher<PlaybackState, Never> {
        $playbackState.eraseToAnyPublisher()
    }

    var supportsVolumeControl: Bool {
        return true
    }

    var supportsFavorite: Bool { Defaults[.spotifyConnected] }

    private var notificationTask: Task<Void, Never>?

    // Constant for time between command and update
    private let commandUpdateDelay: Duration = .milliseconds(25)

    private var lastArtworkURL: String?
    private var artworkFetchTask: Task<Void, Never>?

    /// How long to trust the like state before asking Spotify again, since it can change in Spotify itself.
    private let favoriteRefreshInterval: TimeInterval = 15
    private var trackURI = ""
    private var lastFavoriteCheck = Date.distantPast
    /// Changes with the track and with every like, so older responses can be ignored.
    private var favoriteRevision = 0
    private var favoriteWrite: Task<Void, Never>?

    init() {
        setupPlaybackStateChangeObserver()
        Task {
            if isActive() {
                await updatePlaybackInfo()
            }
        }
    }

    private func setupPlaybackStateChangeObserver() {
        notificationTask = Task { @Sendable [weak self] in
            for await _ in AppleScriptControllerSupport.playerInfoNotifications(named: "com.spotify.client.PlaybackStateChanged") {
                await self?.updatePlaybackInfo()
            }
        }
    }

    deinit {
        notificationTask?.cancel()
        artworkFetchTask?.cancel()
    }

    // MARK: - Protocol Implementation
    func play() async { await executeCommand("play") }
    func pause() async { await executeCommand("pause") }
    func togglePlay() async { await executeCommand("playpause") }
    func nextTrack() async { await executeCommand("next track") }
    func previousTrack() async {
        await executeAndRefresh("previous track")
    }

    func seek(to time: Double) async {
        await executeAndRefresh("set player position to \(time)")
    }

    func toggleShuffle() async {
        await executeAndRefresh("set shuffling to not shuffling")
    }

    func toggleRepeat() async {
        await executeAndRefresh("set repeating to not repeating")
    }

    func setVolume(_ level: Double) async {
        let clampedLevel = max(0.0, min(1.0, level))
        let volumePercentage = Int(clampedLevel * 100)
        await executeCommand("set sound volume to \(volumePercentage)")
        try? await Task.sleep(for: commandUpdateDelay)
        await updatePlaybackInfo()
    }

    func setFavorite(_ favorite: Bool) async {
        let uri = trackURI
        guard supportsFavorite, Self.canSave(uri) else { return }

        favoriteRevision += 1
        let revision = favoriteRevision
        playbackState.isFavorite = favorite

        // Queued so quick double clicks reach Spotify in order.
        let previousWrite = favoriteWrite
        let write = Task {
            await previousWrite?.value
            do {
                try await SpotifyAccount.shared.setSaved(favorite, uri: uri)
                if revision == favoriteRevision { lastFavoriteCheck = Date() }
            } catch {
                SpotifyAccount.shared.report(error)
                if revision == favoriteRevision { playbackState.isFavorite = !favorite }
            }
        }
        favoriteWrite = write
        await write.value
    }

    func isActive() -> Bool {
        NSWorkspace.shared.runningApplications.contains { $0.bundleIdentifier == playbackState.bundleIdentifier }
    }

    func updatePlaybackInfo() async {
        guard let descriptor = try? await fetchPlaybackInfoAsync() else { return }
        guard descriptor.numberOfItems >= 10 else { return }

        let isPlaying = descriptor.atIndex(1)?.booleanValue ?? false
        let currentTrack = descriptor.atIndex(2)?.stringValue ?? "Unknown"
        let currentTrackArtist = descriptor.atIndex(3)?.stringValue ?? "Unknown"
        let currentTrackAlbum = descriptor.atIndex(4)?.stringValue ?? "Unknown"
        let currentTime = descriptor.atIndex(5)?.doubleValue ?? 0
        let duration = (descriptor.atIndex(6)?.doubleValue ?? 0)/1000
        let isShuffled = descriptor.atIndex(7)?.booleanValue ?? false
        let isRepeating = descriptor.atIndex(8)?.booleanValue ?? false
        let volumePercentage = descriptor.atIndex(9)?.int32Value ?? 50
        let artworkURL = descriptor.atIndex(10)?.stringValue ?? ""
        let trackURI = descriptor.atIndex(11)?.stringValue ?? ""

        var state = PlaybackState(
            bundleIdentifier: MediaAppBundleID.spotify,
            isPlaying: isPlaying,
            title: currentTrack,
            artist: currentTrackArtist,
            album: currentTrackAlbum,
            currentTime: currentTime,
            duration: duration,
            playbackRate: 1,
            isShuffled: isShuffled,
            repeatMode: isRepeating ? .all : .off,
            lastUpdated: Date(),
            artwork: nil,
            volume: Double(volumePercentage) / 100.0
        )

        if artworkURL == lastArtworkURL, let existingArtwork = self.playbackState.artwork {
            state.artwork = existingArtwork
        }

        publish(state, trackURI: trackURI)

        if !artworkURL.isEmpty, let url = URL(string: artworkURL) {
            guard artworkURL != lastArtworkURL || state.artwork == nil else { return }
            artworkFetchTask?.cancel()

            artworkFetchTask = Task {
                do {
                    let data = try await ImageService.shared.fetchImageData(from: url)

                    await MainActor.run { [weak self] in
                        guard let self, self.trackURI == trackURI else { return }
                        self.playbackState.artwork = data
                        self.lastArtworkURL = artworkURL
                        self.artworkFetchTask = nil
                    }
                } catch {
                    await MainActor.run { [weak self] in
                        self?.artworkFetchTask = nil
                    }
                }
            }
        }
    }

// MARK: - Private Methods

    private func publish(_ newState: PlaybackState, trackURI newURI: String) {
        var state = newState
        if newURI == trackURI {
            state.isFavorite = supportsFavorite && playbackState.isFavorite
        } else {
            trackURI = newURI
            favoriteRevision += 1
            lastFavoriteCheck = .distantPast
        }
        playbackState = state
        refreshFavoriteIfNeeded()
    }

    private func refreshFavoriteIfNeeded() {
        guard supportsFavorite, Self.canSave(trackURI),
              Date().timeIntervalSince(lastFavoriteCheck) > favoriteRefreshInterval else { return }
        lastFavoriteCheck = Date()

        let uri = trackURI
        let revision = favoriteRevision
        Task { [weak self] in
            do {
                let isSaved = try await SpotifyAccount.shared.isSaved(uri: uri)
                guard let self, self.favoriteRevision == revision,
                      self.playbackState.isFavorite != isSaved else { return }
                self.playbackState.isFavorite = isSaved
            } catch {
                NSLog("[Spotify] Couldn't check like state: \(error.localizedDescription)")
            }
        }
    }

    /// Ads and local files can't be saved to a Spotify library.
    private static func canSave(_ uri: String) -> Bool {
        uri.hasPrefix("spotify:track:") || uri.hasPrefix("spotify:episode:")
    }

    private func executeCommand(_ command: String) async {
        await AppleScriptControllerSupport.executeCommand(command, appName: "Spotify")
    }

    private func executeAndRefresh(_ command: String) async {
        await executeCommand(command)
        try? await Task.sleep(for: commandUpdateDelay)
        await updatePlaybackInfo()
    }

    private func fetchPlaybackInfoAsync() async throws -> NSAppleEventDescriptor? {
        let script = """
        tell application "Spotify"
            set isRunning to true
            try
                set playerState to player state is playing
                set currentTrackName to name of current track
                set currentTrackArtist to artist of current track
                set currentTrackAlbum to album of current track
                set trackPosition to player position
                set trackDuration to duration of current track
                set shuffleState to shuffling
                set repeatState to repeating
                set currentVolume to sound volume
                set artworkURL to artwork url of current track
                set trackURI to id of current track
                return {playerState, currentTrackName, currentTrackArtist, currentTrackAlbum, trackPosition, trackDuration, shuffleState, repeatState, currentVolume, artworkURL, trackURI}
            on error
                return {false, "Unknown", "Unknown", "Unknown", 0, 0, false, false, 50, "", ""}
            end try
        end tell
        """

        return try await AppleScriptHelper.execute(script)
    }
}

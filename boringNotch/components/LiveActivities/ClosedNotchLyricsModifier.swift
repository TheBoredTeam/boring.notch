//
//  ClosedNotchLyricsModifier.swift
//  boringNotch
//
//  The line of lyrics that is being sung, for the closed notch.
//

import Defaults
import SwiftUI

extension View {
    /// For the music live activity. Changes nothing while there are no synced lyrics.
    /// - Parameter isBelowNotch: Tells whether the activity is taller than the notch now.
    func closedNotchLyrics(isBelowNotch: Binding<Bool>) -> some View {
        modifier(ClosedNotchLyricsModifier(isBelowNotch: isBelowNotch))
    }
}

private struct ClosedNotchLyricsModifier: ViewModifier {
    private struct Line: Equatable {
        let start: Double
        let text: String
        /// Seconds until the next line. nil for the last one.
        let duration: Double?
    }

    /// Everything that decides which line is shown and when the next one comes.
    private struct Playback: Equatable {
        let isPlaying: Bool
        let rate: Double
        let elapsedTime: TimeInterval
        let timestamp: Date
        let songDuration: TimeInterval
        let lyrics: [String]
    }

    /// Lines appear slightly early, so that they can be read when the singing starts.
    private static let lead = 0.2
    /// Longer than between two songs, so that the notch does not shrink and grow again.
    private static let shortestGap = 1.0
    private static let rowHeight: CGFloat = 22

    @EnvironmentObject private var vm: BoringViewModel
    @ObservedObject private var coordinator = BoringViewCoordinator.shared
    @ObservedObject private var musicManager = MusicManager.shared
    @ObservedObject private var lyricsService = LyricsService.shared
    @Default(.showClosedNotchLyrics) private var isEnabled
    @Binding var isBelowNotch: Bool
    @State private var line: Line?

    /// Sneak peeks and notices need the same place for a moment.
    private var visibleLine: Line? {
        guard isEnabled, !coordinator.expandingView.show, !coordinator.shouldShowSneakPeek(on: vm.screenUUID)
        else { return nil }
        return line
    }

    private var playback: Playback {
        Playback(
            isPlaying: musicManager.isPlaying && musicManager.playbackRate > 0,
            rate: musicManager.playbackRate,
            elapsedTime: musicManager.elapsedTime,
            timestamp: musicManager.timestampDate,
            songDuration: musicManager.songDuration,
            lyrics: lyricsService.syncedLyrics.map { "\($0.time) \($0.text)" }
        )
    }

    func body(content: Content) -> some View {
        // There are no pixels in the middle of a real notch, so there the lyrics get a row of their own.
        let needsRow = visibleLine != nil && vm.hasNotch
        content
            .padding(.bottom, needsRow ? Self.rowHeight : 0)
            .overlay(alignment: .bottom) {
                if let visibleLine {
                    row(visibleLine)
                        .frame(
                            width: needsRow ? nil : vm.closedNotchSize.width - cornerRadiusInsets.closed.top,
                            height: needsRow ? Self.rowHeight : vm.effectiveClosedNotchHeight
                        )
                        .clipped()
                        .transition(.opacity)
                }
            }
            .onChange(of: needsRow, initial: true) { isBelowNotch = needsRow }
            .onDisappear { isBelowNotch = false }
            .task(id: playback) { await followPlayback() }
            .onChange(of: isEnabled) { _, isEnabled in
                // Lyrics are looked up when a song starts, but this one is already playing.
                guard isEnabled, lyricsService.syncedLyrics.isEmpty, !lyricsService.isFetchingLyrics else { return }
                Task {
                    await lyricsService.fetchLyrics(
                        bundleIdentifier: musicManager.bundleIdentifier,
                        title: musicManager.songTitle,
                        artist: musicManager.artistName
                    )
                }
            }
    }

    private func row(_ line: Line) -> some View {
        GeometryReader { geometry in
            let font = Font.callout.weight(.medium)
            ViewThatFits(in: .horizontal) {
                Text(line.text)
                    .font(font)
                    .foregroundStyle(.white)
                    .lineLimit(1)
                TimedLyricText(
                    line.text,
                    font: font,
                    nsFont: .callout,
                    color: .white,
                    displayDuration: line.duration,
                    animationID: line.start,
                    frameWidth: geometry.size.width
                )
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .id(line.start)
            .transition(.push(from: .bottom))
        }
    }

    /// Changes the line whenever the next one starts.
    private func followPlayback() async {
        while playback.isPlaying, !lyricsService.syncedLyrics.isEmpty {
            let position = musicManager.estimatedPlaybackPosition() + Self.lead
            let current = lyricsService.lyricLineContext(at: position)
            let hasStarted = current.startTime <= position
            let next = hasStarted ? current.endTime : current.startTime
            let duration = next.map { max(0.05, ($0 - position) / musicManager.playbackRate) }

            if hasStarted {
                show(Line(start: current.startTime, text: current.text, duration: duration))
            } else if let duration, duration > Self.shortestGap {
                show(nil)
            }
            guard let duration else { return }
            // By default, sleeping may take up to 10 % longer. After a long line that would be noticeable.
            do { try await Task.sleep(for: .seconds(duration), tolerance: .milliseconds(20)) } catch { return }
        }

        do { try await Task.sleep(for: .seconds(Self.shortestGap)) } catch { return }
        show(nil)
    }

    private func show(_ newLine: Line?) {
        guard newLine?.start != line?.start || newLine?.text != line?.text else { return }
        withAnimation(.smooth(duration: 0.35)) { line = newLine }
    }
}

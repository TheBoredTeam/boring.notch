//
//  LiveLyricsView.swift
//  boringNotch
//

import SwiftUI

/// The sung line of the lyrics, under the artist name.
struct LiveLyricsView: View {
    static let height: CGFloat = 20

    /// Width of the song title column, which the lyrics line up with.
    let width: CGFloat
    @ObservedObject var lyricsService = LyricsService.shared

    var body: some View {
        content
            .frame(width: width, height: Self.height, alignment: .leading)
    }

    @ViewBuilder
    private var content: some View {
        if lyricsService.isFetchingLyrics {
            LyricsDots(isBreathing: false)
                .opacity(0.3)
        } else {
            let timeline = LyricsTimeline(lines: lyricsService.syncedLyrics, breakTimes: lyricsService.breakTimes)
            if timeline.hasLines {
                // A new identity per song starts on its own line, without a transition.
                SyncedLyricsStrip(timeline: timeline, width: width)
                    .id(timeline)
            } else {
                PlainLyricsStrip(text: lyricsService.currentLyrics, width: width)
                    .id(lyricsService.currentLyrics)
            }
        }
    }
}

/// Everything the playback position is extrapolated from.
struct PlaybackClock: Equatable {
    let isPlaying: Bool
    let elapsedTime: TimeInterval
    let timestampDate: Date
    let playbackRate: Double
    let duration: TimeInterval
}

private struct SyncedLyricsStrip: View {
    /// A line appears slightly before it is sung, so it has faded in on time.
    private static let lead: TimeInterval = 0.25
    private static let minimumSleep: TimeInterval = 0.02

    let timeline: LyricsTimeline
    let width: CGFloat

    @ObservedObject var musicManager = MusicManager.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var activeIndex: Int?

    init(timeline: LyricsTimeline, width: CGFloat) {
        self.timeline = timeline
        self.width = width
        // Start on the right line so opening the notch does not animate to it.
        let position = MusicManager.shared.estimatedPlaybackPosition() + Self.lead
        _activeIndex = State(initialValue: timeline.activeIndex(at: position))
    }

    var body: some View {
        ZStack(alignment: .leading) {
            if let index = activeIndex {
                let row = timeline.rows[index]
                rowView(row)
                    .id(row.id)
                    .transition(transition)
            }
        }
        .frame(width: width, height: LiveLyricsView.height, alignment: .leading)
        .animation(.easeOut(duration: 0.45), value: activeIndex)
        .task(id: clock) {
            await followPlayback()
        }
    }

    /// The old line leaves before the new one sharpens, so two sharp texts never overlap.
    private var transition: some Transition {
        let fade = LyricsBlurTransition(isBlurred: !reduceMotion)
        return AsymmetricTransition(
            insertion: fade.animation(.easeOut(duration: 0.45).delay(0.1)),
            removal: fade.animation(.easeOut(duration: 0.35))
        )
    }

    @ViewBuilder
    private func rowView(_ row: LyricsTimeline.Row) -> some View {
        switch row.kind {
        case .line(let text):
            KaraokeLine(
                text: text,
                start: row.start,
                gap: row.end.map { $0 - row.start },
                width: width,
                clock: clock
            )
        case .interlude:
            LyricsDots(isBreathing: musicManager.isPlaying && !reduceMotion)
        }
    }

    private var clock: PlaybackClock {
        PlaybackClock(
            isPlaying: musicManager.isPlaying,
            elapsedTime: musicManager.elapsedTime,
            timestampDate: musicManager.timestampDate,
            playbackRate: musicManager.playbackRate,
            duration: musicManager.songDuration
        )
    }

    /// Sleeps from one row to the next instead of polling.
    private func followPlayback() async {
        while !Task.isCancelled {
            let position = musicManager.estimatedPlaybackPosition() + Self.lead
            activeIndex = timeline.activeIndex(at: position)

            // The estimate stops at the duration, so later rows are never reached.
            guard musicManager.isPlaying, musicManager.playbackRate > 0,
                  let next = timeline.nextChange(after: position),
                  next <= musicManager.songDuration
            else {
                return
            }

            let delay = max((next - position) / musicManager.playbackRate, Self.minimumSleep)
            do {
                try await Task.sleep(for: .seconds(delay))
            } catch {
                return
            }
        }
    }
}

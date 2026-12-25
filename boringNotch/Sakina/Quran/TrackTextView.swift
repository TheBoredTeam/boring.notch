import SakinaKit
import SwiftUI

struct TrackTextFrame: PreferenceKey {
    static let defaultValue: Anchor<CGRect>? = nil

    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = value ?? nextValue()
    }
}

struct TrackTextOverlay: View {
    @Environment(\.layoutDirection) private var layoutDirection

    let anchor: Anchor<CGRect>

    var body: some View {
        GeometryReader { proxy in
            let frame = proxy[anchor]
            TrackTextView(width: frame.width)
                .environment(\.layoutDirection, layoutDirection)
                .frame(width: frame.width, height: frame.height)
                .offset(x: frame.minX, y: frame.minY)
        }
        .environment(\.layoutDirection, .leftToRight)
    }
}

private struct TrackTextView: View {
    private struct Report: Equatable {
        let place: TimeInterval
        let date: Date
        let rate: Double
        let length: TimeInterval
    }

    private struct Playback {
        let place: (Date) -> TimeInterval
        let rate: Double
        let jump: Int

        var isRunning: Bool { rate > 0 }
    }

    let width: CGFloat

    @EnvironmentObject private var vm: BoringViewModel
    @ObservedObject private var music = MusicManager.shared
    @State private var clock: PlaybackClock?
    private let trackText = TrackText.shared

    var body: some View {
        ZStack(alignment: .leading) {
            if let playback { text(following: playback) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .onChange(of: report, initial: true) { read(report) }
    }

    @ViewBuilder
    private func text(following playback: Playback) -> some View {
        switch trackText.content {
        case .verses(let timeline, let surah):
            VerseView(
                timeline: timeline, surah: surah, size: 15, color: .prayerGold, alignment: .leading,
                showsSurahName: false, scrollsByLine: true, place: playback.place, isPlaying: playback.isRunning,
                rate: playback.rate, jump: playback.jump,
                onScrollAreaHover: { vm.isHoveringCalendar = $0 }
            )
        case .lyrics(.synced(let lyrics)):
            LineFollower(
                lines: lyrics, place: playback.place, isPlaying: playback.isRunning, rate: playback.rate,
                jump: playback.jump, nextChange: lyrics.nextChange
            ) {
                LyricsLines(lines: lyrics.lines(at: $0))
            }
        case .lyrics(.plain(let text)):
            MarqueeText(
                .constant(text.split(whereSeparator: \.isNewline).joined(separator: " ")),
                font: .subheadline, nsFont: .subheadline, textColor: .gray, frameWidth: width
            )
            .opacity(music.isPlaying ? 1 : 0)
        case .none, .loading:
            EmptyView()
        }
    }

    private var playback: Playback? {
        if let player = music.quranPlayer {
            return Playback(
                place: { _ in player.playedPlace }, rate: player.isAdvancing ? 1 : 0, jump: music.positionJump
            )
        }
        return clock.map { Playback(place: $0.place, rate: $0.rate, jump: $0.corrections) }
    }

    private var report: Report {
        Report(
            place: music.elapsedTime, date: music.timestampDate, rate: music.isPlaying ? music.playbackRate : 0,
            length: music.songDuration
        )
    }

    private func read(_ report: Report) {
        let now = Date.now
        let place = music.estimatedPlaybackPosition(at: now)
        if clock == nil {
            clock = PlaybackClock(place: place, rate: report.rate, at: now)
        } else {
            clock?.report(place: place, rate: report.rate, at: now)
        }
    }
}

private struct LyricsLines: View {
    let lines: (current: SyncedLyrics.Line?, next: SyncedLyrics.Line?)

    @Environment(\.layoutDirection) private var layoutDirection

    var body: some View {
        ViewThatFits(in: .vertical) {
            VStack(alignment: .leading, spacing: 3) {
                current
                    .fixedSize(horizontal: false, vertical: true)
                line(lines.next)
                    .foregroundStyle(Color.prayerSecondary.opacity(0.7))
                    .lineLimit(1)
            }
            current
                .lineLimit(2)
                .minimumScaleFactor(0.8)
        }
        .font(.system(size: 13))
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private var current: some View {
        line(lines.current)
            .foregroundStyle(.white)
    }

    private func line(_ line: SyncedLyrics.Line?) -> some View {
        Text(line?.text ?? " ")
            .environment(\.layoutDirection, direction(of: line?.text ?? ""))
    }

    private func direction(of text: String) -> LayoutDirection {
        switch TextDirection.firstStrong(in: text) {
        case .leftToRight: .leftToRight
        case .rightToLeft: .rightToLeft
        case nil: layoutDirection
        }
    }
}

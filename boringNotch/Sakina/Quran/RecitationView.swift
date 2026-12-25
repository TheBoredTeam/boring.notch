import Defaults
import SakinaKit
import SwiftUI

struct RecitationView: View {
    @Default(.showsVerses) private var showsVerses

    let player: QuranPlayer
    let reciter: Reciter.ID
    let surah: Int
    let text: PrayerTimeText
    let onScrollAreaHover: (Bool) -> Void
    let close: () -> Void

    @State private var line = VerseTimeline.Line.surahName
    @State private var jump = 0

    var body: some View {
        VStack(spacing: 2) {
            header
                .frame(height: 20)
            verse
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            controls
                .frame(height: 20)
        }
        .onReceive(MusicManager.shared.$positionJump) { jump = $0 }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Text(title)
                .font(.system(size: 11.5, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(.white)
            Spacer()
            Text(Recitations.reciters.first { $0.id == reciter }?.name.text(in: CityCatalog.language) ?? "")
                .font(.system(size: 11.5))
                .foregroundStyle(Color.prayerSecondary)
            Button(action: close) {
                Image(systemName: "xmark")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 20, height: 20)
                    .background(Color.prayerControl, in: Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Back to the surahs")
        }
        .lineLimit(1)
    }

    @ViewBuilder
    private var verse: some View {
        if showsVerses, let timeline = player.timeline {
            VerseView(
                timeline: timeline, surah: surah, size: 20, place: { _ in player.playedPlace },
                isPlaying: player.isAdvancing, jump: jump, onLineChange: { line = $0 },
                onScrollAreaHover: onScrollAreaHover
            )
        } else {
            VStack(spacing: 6) {
                SurahTitle(surah: surah, size: 20)
                if showsVerses, player.lacksVerses {
                    Text("No verse times for this recording")
                        .font(.system(size: 11.5))
                        .foregroundStyle(Color.prayerSecondary)
                }
            }
            .accessibilityElement(children: .combine)
        }
    }

    private var controls: some View {
        HStack(spacing: 12) {
            HStack(spacing: 12) {
                control("backward.end.fill", label: "Previous verse", action: player.previousTrack)
                    .disabled(!player.canGoBack)
                playButton
                PlaceFollower(player: player, jump: jump) {
                    control("forward.end.fill", label: "Next verse", action: player.nextTrack)
                        .disabled(!player.canGoForward)
                }
            }
            .environment(\.layoutDirection, .leftToRight)
            if player.phase == .failed {
                Button("Not answering, try again") { player.choose(.surah(reciter: reciter, number: surah)) }
                    .buttonStyle(.plain)
                    .font(.system(size: 11.5))
                    .foregroundStyle(Color.prayerGold)
                Spacer()
            } else {
                TimeBar(player: player, text: text, jump: jump)
            }
        }
    }

    @ViewBuilder
    private var playButton: some View {
        if player.phase == .connecting {
            Button { act(player.togglePlay) } label: {
                ProgressView()
                    .controlSize(.mini)
                    .frame(width: 20, height: 20)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Stop")
            .accessibilityValue("Connecting")
        } else if player.phase == .playing {
            control("pause.fill", label: "Pause", action: player.togglePlay)
        } else {
            control("play.fill", label: "Play", action: player.togglePlay)
        }
    }

    private var title: String {
        let name = QuranPages.surahNames[surah - 1].text(in: CityCatalog.language)
        guard showsVerses, case .verse(let number) = line, player.timeline != nil else { return name }
        let count = QuranText.bundled.verseCount(of: surah)
        return String(localized: "\(name) · verse \(text.number(number)) of \(text.number(count))")
    }

    private func control(
        _ symbol: String, label: LocalizedStringKey, action: @escaping @MainActor () async -> Void
    ) -> some View {
        Button { act(action) } label: {
            Image(systemName: symbol)
                .font(.system(size: 13))
                .foregroundStyle(.white)
                .frame(width: 20, height: 20)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private func act(_ action: @escaping @MainActor () async -> Void) {
        Task { await action() }
    }
}

private struct TimeBar: View {
    let player: QuranPlayer
    let text: PrayerTimeText
    let jump: Int

    var body: some View {
        Group {
            if player.isAdvancing {
                TimelineView(.periodic(from: .now, by: 1)) { _ in track }
            } else {
                track
            }
        }
        .id(jump)
    }

    private var track: some View {
        let place = min(player.playedPlace, player.length)
        return HStack(spacing: 12) {
            Text(text.playbackTime(place))
            GeometryReader { proxy in
                Rectangle()
                    .fill(Color.prayerGold)
                    .frame(width: player.length > 0 ? proxy.size.width * place / player.length : 0)
            }
            .background(Color.prayerSecondary.opacity(0.26))
            .clipShape(Capsule())
            .frame(height: 4)
            Text(text.playbackTime(player.length))
        }
        .font(.system(size: 10.5))
        .monospacedDigit()
        .foregroundStyle(Color.prayerSecondary)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(text.playbackTime(place)) of \(text.playbackTime(player.length))")
        .accessibilityAddTraits(.isStaticText)
    }
}

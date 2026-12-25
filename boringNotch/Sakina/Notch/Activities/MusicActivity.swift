import Combine
import Defaults
import SakinaKit
import SwiftUI

@MainActor
final class MusicActivity: NotchActivityContent {
    let id = NotchActivityID.music
    private var source: AnyCancellable?

    func start() {
        let music = MusicManager.shared
        let coordinator = BoringViewCoordinator.shared
        let isWanted = coordinator.objectWillChange
            .receive(on: DispatchQueue.main)
            .map { coordinator.musicLiveActivityEnabled }
            .prepend(coordinator.musicLiveActivityEnabled)
            .removeDuplicates()
        source = Publishers.CombineLatest4(music.$isPlaying, music.$isConnecting, music.$isPlayerIdle, isWanted)
            .map { isPlaying, isConnecting, isPlayerIdle, isWanted in
                let isActive = isPlaying || isConnecting
                return isWanted && (isActive || !isPlayerIdle) ? NotchRequest.music(isPlaying: isActive) : nil
            }
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { request in
                MainActor.assumeIsolated {
                    if let request {
                        NotchSlotController.shared.post(request)
                    } else {
                        NotchSlotController.shared.withdraw(.music)
                    }
                }
            }
    }

    func wings(in context: NotchContext) -> NotchWings? {
        .sides(
            width: nil,
            gap: context.vm.closedNotchSize.width + 10,
            leading: AnyView(MusicArtwork(albumArt: context.albumArt)),
            trailing: AnyView(MusicSpectrum(albumArt: context.albumArt, gestureProgress: context.gestureProgress))
        )
    }
}

@MainActor
final class SongTitleActivity: NotchActivityContent {
    let id = NotchActivityID.songTitle

    func row(in context: NotchContext) -> AnyView? {
        AnyView(SongTitleRow())
    }

    func ended(_ reason: NotchEndReason) {
        let coordinator = BoringViewCoordinator.shared
        guard coordinator.sneakPeek.type == .music else { return }
        coordinator.sneakPeek.show = false
    }
}

private struct MusicArtwork: View {
    @EnvironmentObject private var vm: BoringViewModel
    @ObservedObject private var coordinator = BoringViewCoordinator.shared
    @ObservedObject private var music = MusicManager.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let albumArt: Namespace.ID

    var body: some View {
        HStack {
            Image(nsImage: music.albumArt)
                .resizable()
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: MusicPlayerImageSizes.cornerRadiusInset.closed))
                .matchedGeometryEffect(id: reduceMotion ? "closedAlbumArt" : "albumArt", in: albumArt)
                .frame(width: vm.musicSide, height: vm.musicSide)
            if coordinator.showsInlineSongTitle {
                MarqueeText(
                    .constant(music.songTitle), textColor: music.inlineTitleColor, minDuration: 0.4, frameWidth: 100
                )
                .frame(width: 100)
                .padding(.trailing, vm.inlineTitleWidth - 100)
                .transition(NotchMotion.transition(.opacity, isReduced: reduceMotion))
            }
        }
    }
}

private struct MusicSpectrum: View {
    @EnvironmentObject private var vm: BoringViewModel
    @ObservedObject private var coordinator = BoringViewCoordinator.shared
    @ObservedObject private var music = MusicManager.shared
    @Default(.useMusicVisualizer) private var usesVisualizer
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let albumArt: Namespace.ID
    let gestureProgress: CGFloat

    var body: some View {
        HStack {
            if coordinator.showsInlineSongTitle {
                Text(music.artistName)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .foregroundStyle(music.inlineTitleColor)
                    .frame(width: vm.inlineTitleWidth, height: 17, alignment: .topTrailing)
                    .transition(NotchMotion.transition(.opacity, isReduced: reduceMotion))
            }
            bars
                .frame(width: vm.musicSide, height: vm.musicSide)
        }
        .padding(.trailing, max(-vm.musicSide, gestureProgress / 4))
    }

    @ViewBuilder private var bars: some View {
        if usesVisualizer {
            Rectangle()
                .fill(Defaults[.coloredSpectrogram] ? Color(nsColor: music.avgColor).gradient : Color.gray.gradient)
                .frame(width: 50, alignment: .center)
                .matchedGeometryEffect(id: "spectrum", in: albumArt)
                .mask {
                    AudioSpectrumView(isPlaying: $music.isPlaying)
                        .frame(width: 16, height: 12)
                }
        } else {
            LottieAnimationContainer()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

private struct SongTitleRow: View {
    @ObservedObject private var music = MusicManager.shared

    var body: some View {
        HStack(alignment: .center) {
            Image(systemName: "music.note")
            GeometryReader { geo in
                MarqueeText(
                    .constant(music.songTitle + " - " + music.artistName),
                    textColor: Defaults[.playerColorTinting]
                        ? Color(nsColor: music.avgColor).ensureMinimumBrightness(factor: 0.6) : .gray,
                    minDuration: 1,
                    frameWidth: geo.size.width
                )
            }
        }
        .foregroundStyle(.gray)
        .padding(.top, 2)
        .padding(.bottom, 10)
    }
}

private extension BoringViewModel {
    var musicSide: CGFloat {
        max(0, effectiveClosedNotchHeight - 12)
    }

    var inlineTitleWidth: CGFloat {
        max(0, (370 - closedNotchSize.width) / 2)
    }
}

private extension BoringViewCoordinator {
    var showsInlineSongTitle: Bool {
        expandingView.show && expandingView.type == .music && Defaults[.sneakPeekStyles] == .inline
    }
}

private extension MusicManager {
    var inlineTitleColor: Color {
        Defaults[.coloredSpectrogram] ? Color(nsColor: avgColor) : .gray
    }
}

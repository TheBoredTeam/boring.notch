import Combine
import Defaults
import SakinaKit
import SwiftUI

@MainActor
final class FaceActivity: NotchActivityContent {
    let id = NotchActivityID.face
    private var source: AnyCancellable?

    func start() {
        let music = MusicManager.shared
        let isWanted = Defaults.publisher(.showNotHumanFace)
            .map(\.newValue)
            .receive(on: DispatchQueue.main)
        source = Publishers.CombineLatest3(music.$isPlaying, music.$isPlayerIdle, isWanted)
            .map { isPlaying, isPlayerIdle, isWanted in
                isWanted && !isPlaying && isPlayerIdle
            }
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { isShowing in
                MainActor.assumeIsolated {
                    if isShowing {
                        NotchSlotController.shared.post(.face())
                    } else {
                        NotchSlotController.shared.withdraw(.face)
                    }
                }
            }
    }

    func wings(in context: NotchContext) -> NotchWings? {
        .whole(AnyView(FaceWings()))
    }
}

private struct FaceWings: View {
    @EnvironmentObject private var vm: BoringViewModel

    var body: some View {
        HStack {
            Color.clear
                .frame(width: max(0, vm.effectiveClosedNotchHeight - 12))
            Color.black
                .frame(width: vm.closedNotchSize.width - 20)
            MinimalFaceFeatures()
        }
        .frame(height: vm.effectiveClosedNotchHeight)
    }
}

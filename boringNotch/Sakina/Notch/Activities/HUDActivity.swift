import SakinaKit
import SwiftUI

@MainActor
final class HUDActivity: NotchActivityContent {
    let id = NotchActivityID.hud

    func wings(in context: NotchContext) -> NotchWings? {
        .whole(AnyView(HUDWings(isHovering: context.$isHovering, gestureProgress: context.$gestureProgress)))
    }

    func row(in context: NotchContext) -> AnyView? {
        AnyView(HUDRow())
    }

    func header(in context: NotchContext) -> AnyView? {
        AnyView(HUDHeader().transition(NotchMotion.transition(.scale(scale: 0.8).combined(with: .opacity))))
    }

    func ended(_ reason: NotchEndReason) {
        let coordinator = BoringViewCoordinator.shared
        guard coordinator.sneakPeek.type != .music else { return }
        coordinator.sneakPeek.show = false
    }
}

private struct HUDWings: View {
    @ObservedObject private var coordinator = BoringViewCoordinator.shared
    @Binding var isHovering: Bool
    @Binding var gestureProgress: CGFloat

    var body: some View {
        InlineHUD(
            type: $coordinator.sneakPeek.type,
            value: $coordinator.sneakPeekValue,
            icon: $coordinator.sneakPeek.icon,
            hoverAnimation: $isHovering,
            gestureProgress: $gestureProgress
        )
    }
}

private struct HUDRow: View {
    @ObservedObject private var coordinator = BoringViewCoordinator.shared

    var body: some View {
        SystemEventIndicatorModifier(
            eventType: $coordinator.sneakPeek.type,
            value: $coordinator.sneakPeekValue,
            icon: $coordinator.sneakPeek.icon,
            sendEventBack: { value in
                switch coordinator.sneakPeek.type {
                case .volume: VolumeManager.shared.setAbsolute(Float32(value))
                case .brightness: BrightnessManager.shared.setAbsolute(value: Float32(value))
                default: break
                }
            }
        )
        .padding(.top, 8)
        .padding(.bottom, 10)
        .padding(.leading, 4)
        .padding(.trailing, 8)
    }
}

private struct HUDHeader: View {
    @ObservedObject private var coordinator = BoringViewCoordinator.shared

    var body: some View {
        OpenNotchHUD(
            type: $coordinator.sneakPeek.type,
            value: $coordinator.sneakPeekValue,
            icon: $coordinator.sneakPeek.icon
        )
    }
}

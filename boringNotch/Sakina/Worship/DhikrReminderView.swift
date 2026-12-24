import Defaults
import SakinaKit
import SwiftUI

struct DhikrReminderView: View {
    let phrase: String

    var body: some View {
        BalancedLines(maxWidth: 240) {
            Text(phrase)
                .font(.dhikr(size: 15))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
        }
        .environment(\.layoutDirection, .rightToLeft)
        .padding(.top, 4)
        .padding(.bottom, 10)
    }
}

extension DhikrReminderView {
    struct Row: ViewModifier {
        private static let sharedSpaces = "Main"

        @EnvironmentObject private var vm: BoringViewModel
        @ObservedObject private var coordinator = BoringViewCoordinator.shared
        @ObservedObject private var fullscreen = FullscreenMediaDetector.shared
        @State private var dhikr: DhikrStep?

        func body(content: Content) -> some View {
            VStack(spacing: 0) {
                content
                if let dhikr, hasRoom {
                    DhikrReminderView(phrase: dhikr.text)
                        .transition(.opacity)
                }
            }
            .onChange(of: DhikrReminder.shared.current) { _, current in
                let shown = hasRoom ? current : nil
                if let shown {
                    DhikrReminder.shared.didShow(shown)
                }
                withAnimation(.smooth) {
                    dhikr = shown
                }
            }
            .onChange(of: hasRoom) {
                if !hasRoom {
                    dhikr = nil
                }
            }
        }

        private var hasRoom: Bool {
            vm.notchState == .closed && !vm.hideOnClosed && !coordinator.sneakPeek.show
                && !showsBatteryNotice && !isFullscreen
        }

        private var showsBatteryNotice: Bool {
            coordinator.expandingView.show && coordinator.expandingView.type == .battery
                && Defaults[.showPowerStatusNotifications]
        }

        private var isFullscreen: Bool {
            fullscreen.fullscreenScreens.contains { $0 == vm.screenUUID || $0 == Self.sharedSpaces }
        }
    }
}

private struct BalancedLines: Layout {
    let maxWidth: CGFloat

    func makeCache(subviews: Subviews) -> ProposedViewSize {
        let widest = ProposedViewSize(width: maxWidth, height: nil)
        guard let text = subviews.first else { return widest }
        let height = text.sizeThatFits(widest).height
        return stride(from: maxWidth, to: 0, by: -4)
            .map { ProposedViewSize(width: $0, height: nil) }
            .prefix { text.sizeThatFits($0).height <= height }
            .last ?? widest
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ProposedViewSize) -> CGSize {
        subviews.first?.sizeThatFits(cache) ?? .zero
    }

    func placeSubviews(
        in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ProposedViewSize
    ) {
        subviews.first?.place(at: CGPoint(x: bounds.midX, y: bounds.minY), anchor: .top, proposal: cache)
    }
}

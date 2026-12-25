import SakinaKit
import SwiftUI

struct NotchSlotWings: View {
    private let context: NotchContext
    @ObservedObject private var vm: BoringViewModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(context: NotchContext) {
        self.context = context
        vm = context.vm
    }

    var body: some View {
        let layout = NotchSlotController.shared.layout(for: vm)
        if let id = layout.wings, let wings = wings(of: id) {
            Group {
                switch wings {
                case .sides(let width, let gap, let leading, let trailing):
                    let timer = timerSide(of: layout.sharedTimer)
                    NotchSides(
                        leadingWidth: width,
                        trailingWidth: timer == nil ? width : timer?.width,
                        gap: gap
                    ) {
                        ZStack(alignment: .leading) {
                            leading
                        }
                        ZStack(alignment: .trailing) {
                            (timer?.view ?? trailing)
                                .id(timer?.id ?? id)
                                .transition(NotchMotion.transition(.opacity, isReduced: reduceMotion))
                        }
                    }
                    .frame(height: vm.closedNotchSize.height)
                case .whole(let view):
                    view
                }
            }
            .id(id)
            .transition(NotchMotion.transition(.opacity, isReduced: reduceMotion))
        } else {
            Color.clear
                .frame(width: vm.closedNotchSize.width - 20, height: vm.effectiveClosedNotchHeight)
        }
    }

    private struct TimerSide {
        let id: NotchActivityID
        let width: CGFloat?
        let view: AnyView
    }

    private func timerSide(of id: NotchActivityID?) -> TimerSide? {
        guard let id, case .sides(let width, _, _, let trailing) = wings(of: id) else { return nil }
        return TimerSide(id: id, width: width, view: trailing)
    }

    private func wings(of id: NotchActivityID) -> NotchWings? {
        NotchSlotController.shared.content(id)?.wings(in: context)
    }
}

struct NotchSlotRow: View {
    private let context: NotchContext
    @ObservedObject private var vm: BoringViewModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(context: NotchContext) {
        self.context = context
        vm = context.vm
    }

    var body: some View {
        if let id = NotchSlotController.shared.layout(for: vm).row,
           let row = NotchSlotController.shared.content(id)?.row(in: context) {
            row
                .id(id)
                .transition(NotchMotion.transition(.opacity, isReduced: reduceMotion))
        }
    }
}

struct NotchSlotHeader: View {
    @Namespace private var albumArt
    @ObservedObject private var vm: BoringViewModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(vm: BoringViewModel) {
        self.vm = vm
    }

    var body: some View {
        if let id = NotchSlotController.shared.layout(for: vm).header,
           let header = NotchSlotController.shared.content(id)?.header(in: context) {
            header
                .id(id)
                .transition(NotchMotion.transition(.opacity, isReduced: reduceMotion))
        }
    }

    private var context: NotchContext {
        NotchContext(
            vm: vm, albumArt: albumArt, isHovering: .constant(false), gestureProgress: .constant(0)
        )
    }
}

private struct NotchSides: Layout {
    let leadingWidth: CGFloat?
    let trailingWidth: CGFloat?
    let gap: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let side = side(of: subviews, height: proposal.height)
        let proposal = ProposedViewSize(width: side, height: proposal.height)
        return CGSize(
            width: 2 * side + gap,
            height: subviews.map { $0.sizeThatFits(proposal).height }.max() ?? 0
        )
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let proposal = ProposedViewSize(width: side(of: subviews, height: bounds.height), height: bounds.height)
        subviews.first?.place(at: CGPoint(x: bounds.minX, y: bounds.midY), anchor: .leading, proposal: proposal)
        subviews.last?.place(at: CGPoint(x: bounds.maxX, y: bounds.midY), anchor: .trailing, proposal: proposal)
    }

    private func side(of subviews: Subviews, height: CGFloat?) -> CGFloat {
        let proposal = ProposedViewSize(width: nil, height: height)
        return zip([leadingWidth, trailingWidth], subviews)
            .map { width, subview in width ?? subview.sizeThatFits(proposal).width }
            .max() ?? 0
    }
}

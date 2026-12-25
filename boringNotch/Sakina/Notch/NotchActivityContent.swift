import SakinaKit
import SwiftUI

@MainActor
protocol NotchActivityContent: AnyObject {
    var id: NotchActivityID { get }
    func wings(in context: NotchContext) -> NotchWings?
    func row(in context: NotchContext) -> AnyView?
    func header(in context: NotchContext) -> AnyView?
    func shown()
    func ended(_ reason: NotchEndReason)
}

extension NotchActivityContent {
    func wings(in context: NotchContext) -> NotchWings? { nil }
    func row(in context: NotchContext) -> AnyView? { nil }
    func header(in context: NotchContext) -> AnyView? { nil }
    func shown() {}
    func ended(_ reason: NotchEndReason) {}
}

struct NotchContext {
    let vm: BoringViewModel
    let albumArt: Namespace.ID
    @Binding var isHovering: Bool
    @Binding var gestureProgress: CGFloat
}

enum NotchWings {
    case sides(width: CGFloat?, gap: CGFloat, leading: AnyView, trailing: AnyView)
    case whole(AnyView)
}

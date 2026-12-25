import AppKit
import SwiftUI

@MainActor
enum NotchMotion {
    nonisolated static var isReduced: Bool {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }

    static func animation(_ full: Animation, isReduced: Bool = NotchMotion.isReduced) -> Animation? {
        isReduced ? nil : full
    }

    static func transition(_ full: AnyTransition, isReduced: Bool = NotchMotion.isReduced) -> AnyTransition {
        isReduced ? .opacity.animation(.easeInOut(duration: 0.2)) : full
    }
}

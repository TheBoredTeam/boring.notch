//
//  Motion.swift
//  boringNotch
//
//  Animations inside the open notch. Opening and closing it use StandardAnimations.
//

import SwiftUI

enum Motion {
    static let tab = Animation.spring(duration: 0.42, bounce: 0.14)
    static let quick = Animation.spring(duration: 0.24, bounce: 0.1)

    static var isReduced: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
}

/// Pages move sideways in the direction of the tab that was chosen.
struct TabSlide: Transition {
    func body(content: Content, phase: TransitionPhase) -> some View {
        // Read when the move happens: the page that leaves was drawn before the direction was known.
        let direction = MainActor.assumeIsolated { BoringViewCoordinator.shared.tabDirection }
        let distance: CGFloat = Motion.isReduced ? 0 : 70 * direction
        content
            .offset(x: phase == .willAppear ? distance : phase == .didDisappear ? -distance : 0)
            .scaleEffect(phase.isIdentity || Motion.isReduced ? 1 : 0.96)
            .blur(radius: phase.isIdentity ? 0 : 6)
            .opacity(phase.isIdentity ? 1 : 0)
    }
}

/// The open notch's content settles down out of the camera area.
struct NotchReveal: Transition {
    func body(content: Content, phase: TransitionPhase) -> some View {
        content
            .scaleEffect(phase.isIdentity || Motion.isReduced ? 1 : 0.9, anchor: .top)
            .offset(y: phase.isIdentity || Motion.isReduced ? 0 : -14)
            .blur(radius: phase.isIdentity ? 0 : 10)
            .opacity(phase.isIdentity ? 1 : 0)
    }

    /// Content leaves faster than the notch shrinks, so it is never squeezed.
    static var transition: AnyTransition {
        .asymmetric(
            insertion: AnyTransition(NotchReveal()).animation(StandardAnimations.open.delay(0.04)),
            removal: AnyTransition(NotchReveal()).animation(.easeOut(duration: 0.14)))
    }
}

//
//  NotchGlassControl.swift
//  boringNotch
//
//  Transparent control styling for the buttons drawn on the notch's glass surface.
//

import SwiftUI

private struct NotchUsesGlassKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// True while the notch shows a glass finish, so its controls can match it.
    var notchUsesGlass: Bool {
        get { self[NotchUsesGlassKey.self] }
        set { self[NotchUsesGlassKey.self] = newValue }
    }
}

/// Draws a control as a transparent, top-lit shape while the notch surface is
/// glass, and falls back to a flat fill on the black surface.
///
/// A real Liquid Glass effect is deliberately not used here: glass placed on
/// top of the glass surface has nothing behind it to sample, and the system
/// paints it as an opaque disc that swallows the icon.
private struct NotchGlassControl<S: Shape>: ViewModifier {
    @Environment(\.notchUsesGlass) private var usesGlass
    let shape: S
    let fallback: Color
    let fallbackStroke: Color?
    let highlighted: Bool

    func body(content: Content) -> some View {
        content.background {
            if usesGlass {
                shape.fill(
                    LinearGradient(
                        colors: [
                            .white.opacity(highlighted ? 0.26 : 0.14),
                            .white.opacity(highlighted ? 0.12 : 0.05),
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                shape.stroke(
                    LinearGradient(
                        colors: [.white.opacity(0.4), .white.opacity(0.08)],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 0.5
                )
            } else {
                shape.fill(fallback)
                if let fallbackStroke {
                    shape.stroke(fallbackStroke, lineWidth: 1)
                }
            }
        }
    }
}

extension View {
    /// Places the control on a transparent shape in `shape` while the notch
    /// surface is glass; otherwise paints `fallback` (optionally outlined) behind it.
    /// `highlighted` brightens the shape, for example while hovered.
    func notchGlassControl<S: Shape>(
        in shape: S,
        fallback: Color = .clear,
        fallbackStroke: Color? = nil,
        highlighted: Bool = false
    ) -> some View {
        modifier(
            NotchGlassControl(
                shape: shape,
                fallback: fallback,
                fallbackStroke: fallbackStroke,
                highlighted: highlighted
            )
        )
    }
}

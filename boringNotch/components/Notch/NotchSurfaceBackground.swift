//
//  NotchSurfaceBackground.swift
//  boringNotch
//
//  The surface painted behind the notch: solid black, Liquid Glass, or Dynamic
//  Glass (black at the camera, frosted through the middle, clear at the bottom).
//

import SwiftUI

/// Whether this Mac can render Liquid Glass (macOS 26 or later).
let liquidGlassAvailable: Bool = {
    if #available(macOS 26.0, *) {
        return true
    }
    return false
}()

/// Paints the notch surface for an already-resolved finish. Anything that is
/// not a glass finish, or cannot be drawn on this system, falls back to black.
struct NotchSurfaceBackground<S: Shape>: View {
    let shape: S
    let finish: NotchFinish
    let glassLevel: Double
    let tinted: Bool

    var body: some View {
        if #available(macOS 26.0, *), finish != .black {
            NotchGlassBackground(shape: shape, finish: finish, glassLevel: glassLevel, tinted: tinted)
                .transition(.opacity)
        } else {
            Color.black
                .transition(.opacity)
        }
    }
}

@available(macOS 26.0, *)
private struct NotchGlassBackground<S: Shape>: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let shape: S
    let finish: NotchFinish
    let glassLevel: Double
    let tinted: Bool

    var body: some View {
        ZStack {
            if finish == .dynamicGlass {
                // Frost is confined to the middle band. The mask reaches zero
                // before the bottom edge so the desktop is completely clear there.
                DynamicGlassFrost(
                    shape: DynamicGlassFrostRegion(level: glassLevel),
                    tinted: tinted
                )
                    .mask {
                        DynamicGlassFrostMask(level: glassLevel)
                    }
                    .clipShape(DynamicGlassFrostRegion(level: glassLevel))
                DynamicGlassMelt(level: glassLevel)
                    .clipShape(shape)
            } else {
                // The standard Liquid Glass finish stays clear across the full shape.
                Color.clear
                    .glassEffect(
                        tinted ? .regular.tint(.black.opacity(0.12)) : .clear,
                        in: shape
                    )
            }
        }
        .animation(
            reduceMotion ? nil : .easeInOut(duration: 0.24),
            value: glassLevel
        )
        .animation(
            reduceMotion ? nil : .easeInOut(duration: 0.28),
            value: finish
        )
        .animation(
            reduceMotion ? nil : .easeInOut(duration: 0.22),
            value: tinted
        )
    }
}

@available(macOS 26.0, *)
private struct DynamicGlassFrost<S: Shape>: View {
    let shape: S
    let tinted: Bool

    @ViewBuilder
    var body: some View {
        if tinted {
            Color.clear
                .glassEffect(.regular.tint(.black.opacity(0.12)), in: shape)
        } else {
            Color.clear
                .glassEffect(.regular, in: shape)
        }
    }
}

/// Bounds the real glass material to the middle of the notch. The bottom 30%
/// contains no glass effect, so it stays fully transparent even if the system
/// glass renderer does not honor a gradient mask.
struct DynamicGlassFrostRegion: Shape {
    var level: Double

    var animatableData: Double {
        get { level }
        set { level = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let top = min(max(level, 0.05), 0.6)
        let proposedBottom = top + (1 - top) * 0.68
        let bottom = min(proposedBottom, 0.7)

        var path = Path()
        path.addRect(
            CGRect(
                x: rect.minX,
                y: rect.minY + rect.height * top,
                width: rect.width,
                height: rect.height * max(0, bottom - top)
            )
        )
        return path
    }
}

/// Softens the entry and exit of the frosted band inside its bounded shape.
struct DynamicGlassFrostMask: View, Animatable {
    var level: Double

    var animatableData: Double {
        get { level }
        set { level = newValue }
    }

    var body: some View {
        LinearGradient(stops: stops, startPoint: .top, endPoint: .bottom)
    }

    private var stops: [Gradient.Stop] {
        let top = min(max(level, 0.05), 0.6)
        let bottom = min(top + (1 - top) * 0.68, 0.7)
        let span = max(bottom - top, 0.001)
        return [
            .init(color: .clear, location: 0),
            .init(color: .clear, location: top),
            .init(color: .white.opacity(0.3), location: top + span * 0.15),
            .init(color: .white.opacity(0.68), location: top + span * 0.25),
            .init(color: .white.opacity(0.68), location: top + span * 0.65),
            .init(color: .white.opacity(0.24), location: top + span * 0.85),
            .init(color: .clear, location: bottom),
            .init(color: .clear, location: 1),
        ]
    }
}

/// Vertical black veil that stays solid through the camera band, then fades
/// away across the middle so the frosted band can emerge below it.
struct DynamicGlassMelt: View {
    let level: Double

    var body: some View {
        LinearGradient(stops: stops, startPoint: .top, endPoint: .bottom)
    }

    private var stops: [Gradient.Stop] {
        let top = min(max(level, 0.05), 0.95)
        let span = 1 - top
        return [
            .init(color: .black, location: 0),
            .init(color: .black, location: top),
            .init(color: .black.opacity(0.5), location: top + span * 0.1),
            .init(color: .black.opacity(0.15), location: top + span * 0.2),
            .init(color: .black.opacity(0), location: top + span * 0.34),
            .init(color: .black.opacity(0), location: 1),
        ]
    }
}

#Preview {
    VStack(spacing: 24) {
        ForEach([0.12, 0.18, 0.3], id: \.self) { level in
            ZStack {
                LinearGradient(
                    colors: [.blue, .purple, .orange],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                NotchSurfaceBackground(
                    shape: NotchShape(topCornerRadius: 6, bottomCornerRadius: 14),
                    finish: .dynamicGlass,
                    glassLevel: level,
                    tinted: false
                )
            }
            .clipShape(NotchShape(topCornerRadius: 6, bottomCornerRadius: 14))
            .frame(width: 200, height: 80)
        }
    }
    .padding()
}

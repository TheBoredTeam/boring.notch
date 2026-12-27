//
//  NotchSurfaceBackground.swift
//  boringNotch
//
//  The surface painted behind the notch: solid black, Liquid Glass, or Dynamic
//  Glass (black at the camera, frosted through the middle, clear at the bottom).
//

import Defaults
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
    let frostLevel: Double
    let clearLevel: Double
    let tinted: Bool

    var body: some View {
        if #available(macOS 26.0, *), finish != .black {
            NotchGlassBackground(
                shape: shape,
                finish: finish,
                glassLevel: glassLevel,
                frostLevel: frostLevel,
                clearLevel: clearLevel,
                tinted: tinted
            )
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
    let frostLevel: Double
    let clearLevel: Double
    let tinted: Bool

    private var sections: DynamicGlassSections {
        DynamicGlassSections(top: glassLevel, frost: frostLevel, clear: clearLevel).normalized
    }

    var body: some View {
        ZStack {
            if finish == .dynamicGlass {
                // Frost is confined to the middle band. The mask reaches zero
                // before the bottom edge so the desktop is completely clear there.
                DynamicGlassFrost(
                    shape: DynamicGlassFrostRegion(top: sections.top, frost: sections.frost),
                    tinted: tinted
                )
                    .mask {
                        DynamicGlassFrostMask(top: sections.top, frost: sections.frost)
                    }
                    .clipShape(DynamicGlassFrostRegion(top: sections.top, frost: sections.frost))
                DynamicGlassMelt(top: sections.top, frost: sections.frost)
                    .clipShape(shape)
            } else {
                LiquidGlassFade(shape: shape)
            }
        }
        .animation(
            reduceMotion ? nil : .easeInOut(duration: 0.24),
            value: sections.top
        )
        .animation(
            reduceMotion ? nil : .easeInOut(duration: 0.24),
            value: sections.frost
        )
        .animation(
            reduceMotion ? nil : .easeInOut(duration: 0.24),
            value: sections.clear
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

/// Clear system glass with the black fade and lower inner rim requested for
/// the Liquid Glass finish. The system glass remains the refraction source.
@available(macOS 26.0, *)
private struct LiquidGlassFade<S: Shape>: View {
    @Default(.glassLipHighlightStrength) private var highlightStrength
    @Default(.glassLipDispersion) private var dispersion
    @Default(.glassLipThickness) private var lipThickness

    let shape: S

    var body: some View {
        ZStack {
            Color.clear
                .glassEffect(.clear, in: shape)

            shape.fill(
                LinearGradient(
                    stops: [
                        .init(color: .black, location: 0),
                        .init(color: .black, location: 0.45),
                        .init(color: .black.opacity(0.6), location: 0.65),
                        .init(color: .black.opacity(0.2), location: 0.82),
                        .init(color: .clear, location: 1),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )

            GeometryReader { geometry in
                Color.white
                    .colorEffect(
                        ShaderLibrary.liquidGlassLip(
                            .float(Float(geometry.size.width)),
                            .float(Float(geometry.size.height)),
                            .float(Float(highlightStrength)),
                            .float(Float(dispersion)),
                            .float(Float(lipThickness))
                        )
                    )
                    .mask { shape.fill(.white) }
            }
            .allowsHitTesting(false)

            shape.stroke(
                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0),
                        .init(color: .clear, location: 0.5),
                        .init(color: .white.opacity(0.14), location: 0.78),
                        .init(color: .white.opacity(0.45), location: 1),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                ),
                lineWidth: 2
            )
        }
        .clipShape(shape)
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

/// Bounds the real glass material to the user-selected middle band. The clear
/// footer contains no glass effect, so it stays transparent even if the system
/// glass renderer does not honor a gradient mask.
struct DynamicGlassFrostRegion: Shape {
    var top: Double
    var frost: Double

    var animatableData: AnimatablePair<Double, Double> {
        get { .init(top, frost) }
        set {
            top = newValue.first
            frost = newValue.second
        }
    }

    func path(in rect: CGRect) -> Path {
        let topBoundary = min(max(top, DynamicGlassSections.minimum), 1 - DynamicGlassSections.minimum * 2)
        let bottom = min(topBoundary + frost, 1 - DynamicGlassSections.minimum)

        var path = Path()
        path.addRect(
            CGRect(
                x: rect.minX,
                y: rect.minY + rect.height * topBoundary,
                width: rect.width,
                height: rect.height * max(0, bottom - topBoundary)
            )
        )
        return path
    }
}

/// Softens the entry and exit of the frosted band inside its bounded shape.
struct DynamicGlassFrostMask: View, Animatable {
    var top: Double
    var frost: Double

    var animatableData: AnimatablePair<Double, Double> {
        get { .init(top, frost) }
        set {
            top = newValue.first
            frost = newValue.second
        }
    }

    var body: some View {
        LinearGradient(stops: stops, startPoint: .top, endPoint: .bottom)
    }

    private var stops: [Gradient.Stop] {
        let topBoundary = min(max(top, DynamicGlassSections.minimum), 1 - DynamicGlassSections.minimum * 2)
        let bottom = min(topBoundary + frost, 1 - DynamicGlassSections.minimum)
        let span = max(bottom - topBoundary, 0.001)
        return [
            .init(color: .clear, location: 0),
            .init(color: .clear, location: topBoundary),
            .init(color: .white.opacity(0.3), location: topBoundary + span * 0.12),
            .init(color: .white.opacity(0.68), location: topBoundary + span * 0.24),
            .init(color: .white.opacity(0.68), location: topBoundary + span * 0.72),
            .init(color: .white.opacity(0.24), location: topBoundary + span * 0.9),
            .init(color: .clear, location: bottom),
            .init(color: .clear, location: 1),
        ]
    }
}

/// Vertical black veil that stays solid through the camera band, then fades
/// away across the middle so the frosted band can emerge below it.
struct DynamicGlassMelt: View {
    let top: Double
    let frost: Double

    var body: some View {
        LinearGradient(stops: stops, startPoint: .top, endPoint: .bottom)
    }

    private var stops: [Gradient.Stop] {
        let topBoundary = min(max(top, DynamicGlassSections.minimum), 1 - DynamicGlassSections.minimum * 2)
        let fade = max(frost, DynamicGlassSections.minimum) * 0.42
        return [
            .init(color: .black, location: 0),
            .init(color: .black, location: topBoundary),
            .init(color: .black.opacity(0.5), location: topBoundary + fade * 0.3),
            .init(color: .black.opacity(0.15), location: topBoundary + fade * 0.65),
            .init(color: .black.opacity(0), location: topBoundary + fade),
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
                    frostLevel: 0.52,
                    clearLevel: 0.30,
                    tinted: false
                )
            }
            .clipShape(NotchShape(topCornerRadius: 6, bottomCornerRadius: 14))
            .frame(width: 200, height: 80)
        }
    }
    .padding()
}

/// The three visible Dynamic Glass zones always fill the full notch height.
/// Changing one zone proportionally redistributes the remaining space across
/// the other two while preserving an 8% minimum for each zone.
struct DynamicGlassSections: Equatable {
    static let minimum = 0.08

    var top: Double
    var frost: Double
    var clear: Double

    var normalized: Self {
        let topBoundary = min(max(top.isFinite ? top : Self.minimum, Self.minimum), 1 - Self.minimum * 2)
        let frostWeight = max(frost.isFinite ? frost : Self.minimum, Self.minimum)
        let clearWeight = max(clear.isFinite ? clear : Self.minimum, Self.minimum)
        let remaining = 1 - topBoundary
        let frostShare = remaining * frostWeight / (frostWeight + clearWeight)
        let frost = min(max(frostShare, Self.minimum), remaining - Self.minimum)
        return Self(top: topBoundary, frost: frost, clear: remaining - frost)
    }

    func replacingTop(_ value: Double) -> Self { replacing(.top, with: value) }
    func replacingFrost(_ value: Double) -> Self { replacing(.frost, with: value) }
    func replacingClear(_ value: Double) -> Self { replacing(.clear, with: value) }

    private enum Zone { case top, frost, clear }

    private func replacing(_ zone: Zone, with rawValue: Double) -> Self {
        let current = normalized
        let value = min(max(rawValue.isFinite ? rawValue : Self.minimum, Self.minimum), 1 - Self.minimum * 2)
        let others: (Double, Double)
        switch zone {
        case .top: others = (current.frost, current.clear)
        case .frost: others = (current.top, current.clear)
        case .clear: others = (current.top, current.frost)
        }

        let remaining = 1 - value
        let oldTotal = others.0 + others.1
        let firstShare = oldTotal > 0 ? remaining * others.0 / oldTotal : remaining / 2
        let first = min(max(firstShare, Self.minimum), remaining - Self.minimum)
        let second = remaining - first
        var result = current
        switch zone {
        case .top: result = Self(top: value, frost: first, clear: second)
        case .frost: result = Self(top: first, frost: value, clear: second)
        case .clear: result = Self(top: first, frost: second, clear: value)
        }
        return result
    }
}

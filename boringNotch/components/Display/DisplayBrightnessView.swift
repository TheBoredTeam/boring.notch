//
//  DisplayBrightnessView.swift
//  boringNotch
//
//  Brightness controls for external displays: the Display tab and the slim Home slider.
//

import SwiftUI

/// Filled capsule slider with a sun icon, horizontal or vertical.
struct BrightnessSlider: View {
    let display: ExternalDisplay
    var axis: Axis = .horizontal

    @ObservedObject private var manager = ExternalDisplayManager.shared
    @State private var isDragging = false
    @State private var isHovering = false

    private var percent: Int { Int((display.brightness * 100).rounded()) }

    var body: some View {
        GeometryReader { geo in
            let isVertical = axis == .vertical
            let length = isVertical ? geo.size.height : geo.size.width
            let thickness = isVertical ? geo.size.width : geo.size.height
            // Never shorter than the round end cap, so the icon always sits on the fill.
            let fill = thickness + (length - thickness) * display.brightness

            ZStack(alignment: isVertical ? .bottom : .leading) {
                Rectangle().fill(.white.opacity(isHovering || isDragging ? 0.2 : 0.14))
                Capsule()
                    .fill(.white)
                    .frame(width: isVertical ? thickness : fill, height: isVertical ? fill : thickness)
                Image(systemName: "sun.max.fill")
                    .font(.system(size: thickness * 0.48, weight: .medium))
                    .foregroundStyle(.black.opacity(0.75))
                    .frame(width: thickness, height: thickness)
            }
            .clipShape(Capsule())
            .contentShape(Capsule())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { drag in
                        isDragging = true
                        let position = isVertical ? length - drag.location.y : drag.location.x
                        let travel = max(length - thickness, 1)
                        manager.setBrightness((position - thickness / 2) / travel, for: display.id)
                    }
                    .onEnded { _ in isDragging = false }
            )
        }
        .animation(isDragging ? nil : .smooth(duration: 0.25), value: display.brightness)
        .animation(.smooth(duration: 0.2), value: isHovering)
        .onHover { isHovering = $0 }
        .help("\(display.name): \(percent)%")
        .accessibilityElement()
        .accessibilityLabel("\(display.name) brightness")
        .accessibilityValue("\(percent)%")
        .accessibilityAdjustableAction { direction in
            let step = direction == .increment ? 0.1 : -0.1
            manager.setBrightness(display.brightness + step, for: display.id)
        }
    }
}

/// Content of the Display tab.
struct DisplayBrightnessView: View {
    @ObservedObject private var manager = ExternalDisplayManager.shared
    @ObservedObject private var coordinator = BoringViewCoordinator.shared

    var body: some View {
        Group {
            if manager.displays.count == 1, let display = manager.displays.first {
                VStack(spacing: 12) {
                    DisplayBrightnessHeading(display: display, font: .headline)
                    BrightnessSlider(display: display)
                        .frame(height: 36)
                    DisplayBrightnessPresets(display: display)
                }
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 12) {
                        ForEach(manager.displays) { display in
                            VStack(spacing: 5) {
                                DisplayBrightnessHeading(display: display, font: .subheadline)
                                BrightnessSlider(display: display)
                                    .frame(height: 26)
                            }
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear { manager.refresh() }
        .onChange(of: manager.displays.isEmpty, initial: true) { _, isEmpty in
            if isEmpty { coordinator.show(.home) }
        }
    }
}

private struct DisplayBrightnessHeading: View {
    let display: ExternalDisplay
    let font: Font

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "display")
                .foregroundStyle(.gray)
            Text(display.name)
                .foregroundStyle(.white)
                .lineLimit(1)
            Spacer()
            Text("\(Int((display.brightness * 100).rounded()))%")
                .foregroundStyle(.gray)
                .monospacedDigit()
        }
        .font(font)
    }
}

private struct DisplayBrightnessPresets: View {
    let display: ExternalDisplay

    var body: some View {
        HStack(spacing: 8) {
            ForEach([0, 25, 50, 75, 100], id: \.self) { percent in
                let isCurrent = Int((display.brightness * 100).rounded()) == percent
                Button {
                    ExternalDisplayManager.shared.setBrightness(Double(percent) / 100, for: display.id)
                } label: {
                    Text("\(percent)%")
                        .font(.caption.weight(.medium))
                        .monospacedDigit()
                        .foregroundStyle(isCurrent ? .white : .gray)
                        .frame(maxWidth: .infinity)
                        .frame(height: 24)
                        .background(Capsule().fill(.white.opacity(isCurrent ? 0.22 : 0.08)))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
    }
}

/// Slim vertical sliders at the edge of the Home tab.
struct HomeBrightnessSliders: View {
    @ObservedObject private var manager = ExternalDisplayManager.shared

    var body: some View {
        // Only while an external display is connected.
        if !manager.displays.isEmpty {
            HStack(spacing: 8) {
                // More would crowd out the music player; the Display tab lists them all.
                ForEach(manager.displays.prefix(2)) { display in
                    BrightnessSlider(display: display, axis: .vertical)
                        .frame(width: 26)
                }
            }
            .padding(.vertical, 6)
            .transition(.move(edge: .trailing).combined(with: .opacity))
        }
    }
}

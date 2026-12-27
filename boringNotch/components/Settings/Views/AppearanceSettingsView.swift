//
//  AppearanceSettingsView.swift
//  boringNotch
//
//  Created by Richard Kunkli on 07/08/2024.
//

import Defaults
import SwiftUI

struct AppearanceSettingsView: View {
    @ObservedObject var coordinator = BoringViewCoordinator.shared
    @Default(.useCustomAccentColor) var useCustomAccentColor
    @Default(.customAccentColorData) var customAccentColorData
    @Default(.notchFinish) private var notchFinish
    @Default(.glassLevel) private var glassLevel
    @Default(.glassFrostLevel) private var glassFrostLevel
    @Default(.glassClearLevel) private var glassClearLevel
    @Default(.tintedGlass) private var tintedGlass
    @Default(.glassLipHighlightStrength) private var glassLipHighlightStrength
    @Default(.glassLipDispersion) private var glassLipDispersion
    @Default(.glassLipThickness) private var glassLipThickness
    @State private var customAccentColor: Color = .accentColor
    @State private var selectedPresetColor: PresetAccentColor?

    var body: some View {
        Form {
            accentColorSection
            notchChromeSection
            #if DEBUG
                if notchFinish == .liquidGlass {
                    liquidGlassDebugTuningSection
                }
            #endif
            idleSection
        }
        .accentColor(.effectiveAccent)
        .navigationTitle("Appearance")
        .onAppear {
            initializeAccentColorState()
        }
    }

    private var accentColorSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 16) {
                // Toggle between system and custom
                Picker("Accent color", selection: $useCustomAccentColor) {
                    Text("System").tag(false)
                    Text("Custom").tag(true)
                }
                .pickerStyle(.segmented)
                .onChange(of: useCustomAccentColor) {
                    if useCustomAccentColor {
                        loadCustomColor()
                    }
                }

                if !useCustomAccentColor {
                    // System accent info
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 12) {
                            AccentCircleButton(
                                isSelected: true,
                                color: .accentColor,
                                isSystemDefault: true
                            ) {}

                            VStack(alignment: .leading, spacing: 2) {
                                Text("Using System Accent")
                                    .font(.body)
                                Text("Your macOS system accent color")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                        }
                    }
                } else {
                    // Custom color options
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Color Presets")
                            .font(.caption)
                            .fontWeight(.semibold)
                            .foregroundStyle(.secondary)

                        HStack(spacing: 12) {
                            ForEach(PresetAccentColor.allCases) { preset in
                                AccentCircleButton(
                                    isSelected: selectedPresetColor == preset,
                                    color: preset.color,
                                    isMulticolor: false
                                ) {
                                    selectedPresetColor = preset
                                    customAccentColor = preset.color
                                    saveCustomColor(preset.color)
                                    forceUiUpdate()
                                }
                            }
                            Spacer()
                        }

                        Divider()
                            .padding(.vertical, 4)

                        // Custom color picker
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Pick a Color")
                                    .font(.body)
                                Text("Choose any color")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }

                            Spacer()

                            ColorPicker(selection: Binding(
                                get: { customAccentColor },
                                set: { newColor in
                                    customAccentColor = newColor
                                    selectedPresetColor = nil
                                    saveCustomColor(newColor)
                                    forceUiUpdate()
                                }
                            ), supportsOpacity: false) {
                                ZStack {
                                    Circle()
                                        .fill(customAccentColor)
                                        .frame(width: 32, height: 32)

                                    if selectedPresetColor == nil {
                                        Circle()
                                            .strokeBorder(.primary.opacity(0.3), lineWidth: 2)
                                            .frame(width: 32, height: 32)
                                    }
                                }
                            }
                            .labelsHidden()
                        }
                    }
                }
            }
            .padding(.vertical, 4)
        } header: {
            Text("Accent color")
        } footer: {
            Text("Choose between your system accent color or customize it with your own selection.")
                .multilineTextAlignment(.trailing)
                .foregroundStyle(.secondary)
                .font(.caption)
        }
    }

    private var notchChromeSection: some View {
        Section {
            Toggle("Always show tabs", isOn: $coordinator.alwaysShowTabs)
            Defaults.Toggle(key: .settingsIconInNotch) {
                Text("Show settings icon in notch")
            }
            if #available(macOS 26.0, *) {
                Picker("Notch finish", selection: $notchFinish) {
                    ForEach(NotchFinish.allCases, id: \.self) { finish in
                        Text(finish.rawValue).tag(finish)
                    }
                }
                if notchFinish != .black {
                    Defaults.Toggle(key: .tintedGlass) {
                        Text("Tinted glass")
                    }
                }
                if notchFinish == .dynamicGlass {
                    dynamicGlassPreview
                    Slider(value: topSectionBinding, in: 0.08...0.84, step: 0.01) {
                        Text("Black top — \(glassSections.top * 100, specifier: "%.0f")%")
                    }
                    Slider(value: frostSectionBinding, in: 0.08...0.84, step: 0.01) {
                        Text("Frosted middle — \(glassSections.frost * 100, specifier: "%.0f")%")
                    }
                    Slider(value: clearSectionBinding, in: 0.08...0.84, step: 0.01) {
                        Text("Clear bottom — \(glassSections.clear * 100, specifier: "%.0f")%")
                    }
                }
            }
        } header: {
            Text("Notch chrome")
        } footer: {
            Text(
                liquidGlassAvailable
                    ? "Adjust the sliders and preview the result above. The proportions stay balanced and add up to the full notch. Glass finishes stay active in Low Power Mode while expanded; the closed notch remains black."
                    : "Glass finishes require macOS 26 or later."
            )
            .foregroundStyle(.secondary)
            .font(.caption)
        }
    }

    private var idleSection: some View {
        Section {
            Defaults.Toggle(key: .showNotHumanFace) {
                Text("Show cool face animation while inactive")
            }
        } header: {
            Text("Idle state")
        }
    }

    #if DEBUG
        private var liquidGlassDebugTuningSection: some View {
            Section("Liquid Glass debug tuning") {
                Slider(value: $glassLipHighlightStrength, in: 0...1, step: 0.01) {
                    HStack {
                        Text("Highlight strength")
                        Spacer()
                        Text(glassLipHighlightStrength, format: .percent.precision(.fractionLength(0)))
                            .foregroundStyle(.secondary)
                    }
                }
                Slider(value: $glassLipDispersion, in: 0...1, step: 0.01) {
                    HStack {
                        Text("Color dispersion")
                        Spacer()
                        Text(glassLipDispersion, format: .percent.precision(.fractionLength(0)))
                            .foregroundStyle(.secondary)
                    }
                }
                Slider(value: $glassLipThickness, in: 0.08...0.45, step: 0.01) {
                    HStack {
                        Text("Lip thickness")
                        Spacer()
                        Text(glassLipThickness, format: .percent.precision(.fractionLength(0)))
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    #endif

    private var dynamicGlassPreview: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Live preview")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Text("Updates with the sliders")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }

            ZStack {
                DynamicGlassPreviewBackdrop()

                NotchSurfaceBackground(
                    shape: NotchShape(topCornerRadius: 8, bottomCornerRadius: 16),
                    finish: .dynamicGlass,
                    glassLevel: glassSections.top,
                    frostLevel: glassSections.frost,
                    clearLevel: glassSections.clear,
                    tinted: tintedGlass
                )
            }
            .frame(height: 94)
            .clipShape(NotchShape(topCornerRadius: 8, bottomCornerRadius: 16))
            .overlay {
                NotchShape(topCornerRadius: 8, bottomCornerRadius: 16)
                    .stroke(.white.opacity(0.2), lineWidth: 1)
                    .allowsHitTesting(false)
            }
            .accessibilityLabel(
                "Dynamic Glass preview: black top \(glassSections.top * 100, specifier: "%.0f") percent, frosted middle \(glassSections.frost * 100, specifier: "%.0f") percent, clear bottom \(glassSections.clear * 100, specifier: "%.0f") percent"
            )
        }
        .padding(.vertical, 4)
    }

    private var glassSections: DynamicGlassSections {
        DynamicGlassSections(top: glassLevel, frost: glassFrostLevel, clear: glassClearLevel).normalized
    }

    private var topSectionBinding: Binding<Double> {
        Binding(
            get: { glassSections.top },
            set: { apply(glassSections.replacingTop($0)) }
        )
    }

    private var frostSectionBinding: Binding<Double> {
        Binding(
            get: { glassSections.frost },
            set: { apply(glassSections.replacingFrost($0)) }
        )
    }

    private var clearSectionBinding: Binding<Double> {
        Binding(
            get: { glassSections.clear },
            set: { apply(glassSections.replacingClear($0)) }
        )
    }

    private func apply(_ sections: DynamicGlassSections) {
        glassLevel = sections.top
        glassFrostLevel = sections.frost
        glassClearLevel = sections.clear
    }

    private func forceUiUpdate() {
        // Force refresh the UI
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: .accentColorChanged, object: nil)
        }
    }

    private func saveCustomColor(_ color: Color) {
        let nsColor = NSColor(color)
        if let colorData = try? NSKeyedArchiver.archivedData(withRootObject: nsColor, requiringSecureCoding: false) {
            Defaults[.customAccentColorData] = colorData
            forceUiUpdate()
        }
    }

    private func loadCustomColor() {
        if let colorData = Defaults[.customAccentColorData],
           let nsColor = try? NSKeyedUnarchiver.unarchivedObject(ofClass: NSColor.self, from: colorData) {
            customAccentColor = Color(nsColor: nsColor)

            // Check if loaded color matches a preset
            selectedPresetColor = nil
            for preset in PresetAccentColor.allCases {
                if colorsAreEqual(Color(nsColor: nsColor), preset.color) {
                    selectedPresetColor = preset
                    break
                }
            }
        }
    }

    private func colorsAreEqual(_ color1: Color, _ color2: Color) -> Bool {
        let nsColor1 = NSColor(color1).usingColorSpace(.sRGB) ?? NSColor(color1)
        let nsColor2 = NSColor(color2).usingColorSpace(.sRGB) ?? NSColor(color2)

        return abs(nsColor1.redComponent - nsColor2.redComponent) < 0.01 &&
               abs(nsColor1.greenComponent - nsColor2.greenComponent) < 0.01 &&
               abs(nsColor1.blueComponent - nsColor2.blueComponent) < 0.01
    }

    private func initializeAccentColorState() {
        if !useCustomAccentColor {
            selectedPresetColor = nil // Multicolor is selected when useCustomAccentColor is false
        } else {
            loadCustomColor()
        }
    }
}

private struct DynamicGlassPreviewBackdrop: View {
    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.10, green: 0.24, blue: 0.42),
                    Color(red: 0.40, green: 0.23, blue: 0.58),
                    Color(red: 0.94, green: 0.48, blue: 0.32),
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            Canvas { context, size in
                let columns = 26
                let rows = 5
                for row in 0..<rows {
                    for column in 0..<columns {
                        let diameter: CGFloat = (row + column).isMultiple(of: 4) ? 4 : 2
                        let point = CGRect(
                            x: CGFloat(column) * size.width / CGFloat(columns - 1) - diameter / 2,
                            y: CGFloat(row) * size.height / CGFloat(rows - 1) - diameter / 2,
                            width: diameter,
                            height: diameter
                        )
                        context.fill(
                            Path(ellipseIn: point),
                            with: .color(.white.opacity((row + column).isMultiple(of: 4) ? 0.85 : 0.4))
                        )
                    }
                }

                for column in 0..<9 {
                    let x = CGFloat(column) * size.width / 8
                    let height = CGFloat(12 + (column * 17) % 40)
                    let bar = CGRect(x: x, y: size.height - height, width: 3, height: height)
                    context.fill(Path(roundedRect: bar, cornerRadius: 1.5), with: .color(.white.opacity(0.75)))
                }
            }
        }
    }
}

// MARK: - Accent color presets

/// macOS-style accent color presets shared by the Appearance settings.
enum PresetAccentColor: String, CaseIterable, Identifiable {
    case blue = "Blue"
    case purple = "Purple"
    case pink = "Pink"
    case red = "Red"
    case orange = "Orange"
    case yellow = "Yellow"
    case green = "Green"
    case graphite = "Graphite"

    var id: String { self.rawValue }

    var color: Color {
        switch self {
        case .blue: return Color(red: 0.0, green: 0.478, blue: 1.0)
        case .purple: return Color(red: 0.686, green: 0.322, blue: 0.871)
        case .pink: return Color(red: 1.0, green: 0.176, blue: 0.333)
        case .red: return Color(red: 1.0, green: 0.271, blue: 0.227)
        case .orange: return Color(red: 1.0, green: 0.584, blue: 0.0)
        case .yellow: return Color(red: 1.0, green: 0.8, blue: 0.0)
        case .green: return Color(red: 0.4, green: 0.824, blue: 0.176)
        case .graphite: return Color(red: 0.557, green: 0.557, blue: 0.576)
        }
    }
}

// MARK: - Accent Circle Button Component
struct AccentCircleButton: View {
    let isSelected: Bool
    let color: Color
    var isSystemDefault: Bool = false
    var isMulticolor: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                // Color circle
                Circle()
                    .fill(color)
                    .frame(width: 32, height: 32)

                // Subtle border
                Circle()
                    .strokeBorder(Color.primary.opacity(0.15), lineWidth: 1)
                    .frame(width: 32, height: 32)

                // Apple-style highlight ring around the middle when selected
                if isSelected {
                    Circle()
                        .strokeBorder(
                            Color.white.opacity(0.5),
                            lineWidth: 2
                        )
                        .frame(width: 28, height: 28)
                }
            }
        }
        .buttonStyle(.plain)
        .help(isSystemDefault ? "Use your macOS system accent color" : "")
    }
}

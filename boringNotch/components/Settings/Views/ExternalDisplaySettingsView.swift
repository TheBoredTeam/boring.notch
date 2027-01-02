//
//  ExternalDisplaySettingsView.swift
//  boringNotch
//

import Defaults
import SwiftUI

struct ExternalDisplaySettings: View {
    @ObservedObject private var manager = ExternalDisplayManager.shared

    var body: some View {
        Form {
            Section {
                Defaults.Toggle(key: .showDisplayTab) {
                    Text("Show Display tab")
                }
                Defaults.Toggle(key: .showHomeBrightnessSlider) {
                    Text("Show brightness slider on Home")
                }
            } header: {
                Text("External display brightness")
            } footer: {
                Text("These appear while a display that supports brightness control is connected.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            Section {
                if manager.displays.isEmpty {
                    Text("No supported display connected. Some monitors need DDC/CI turned on in their own menu.")
                        .foregroundStyle(.secondary)
                }
                ForEach(manager.displays) { display in
                    LabeledContent(display.name, value: "\(Int((display.brightness * 100).rounded()))%")
                }
            } header: {
                Text("Connected displays")
            }
        }
        .accentColor(.effectiveAccent)
        .navigationTitle("Display")
        .onAppear { manager.refresh() }
    }
}

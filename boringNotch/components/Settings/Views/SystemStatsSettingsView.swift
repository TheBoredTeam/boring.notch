//
//  SystemStatsSettingsView.swift
//  boringNotch
//

import Defaults
import SwiftUI

struct SystemStatsSettingsView: View {
    var body: some View {
        Form {
            Section {
                Defaults.Toggle(key: .systemStatsEnabled) {
                    Text("Show Stats tab")
                }
            } header: {
                Text("General")
            } footer: {
                Text("Adds a tab with CPU and memory usage. Stats update every half second while the notch is open, and stop as soon as it closes.")
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
        .navigationTitle("System Stats")
    }
}

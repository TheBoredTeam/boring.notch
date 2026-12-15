//
//  SystemStatsSettingsView.swift
//  boringNotch
//

import Defaults
import SwiftUI

struct SystemStatsSettingsView: View {
    @Default(.systemStatsEnabled) private var enabled
    @Default(.systemStatsRefreshInterval) private var refreshInterval

    var body: some View {
        Form {
            Section {
                Defaults.Toggle(key: .systemStatsEnabled) {
                    Text("Show Stats tab")
                }
                Picker("Refresh every", selection: $refreshInterval) {
                    Text("1 second").tag(1.0)
                    Text("2 seconds").tag(2.0)
                    Text("5 seconds").tag(5.0)
                }
                .disabled(!enabled)
            } header: {
                Text("General")
            } footer: {
                Text("Adds a tab with CPU and memory usage. Stats are only measured while the tab is open.")
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
        .navigationTitle("System Stats")
    }
}

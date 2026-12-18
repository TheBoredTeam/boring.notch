//
//  GeneralSettingsView.swift
//  boringNotch
//
//  Created by Richard Kunkli on 07/08/2024.
//

import Defaults
import LaunchAtLogin
import SwiftUI

struct GeneralSettings: View {
    @State private var screens: [(uuid: String, name: String)] = NSScreen.screens.compactMap { screen in
        guard let uuid = screen.displayUUID else { return nil }
        return (uuid, screen.localizedName)
    }
    @State private var appLanguage = Bundle.main.bundleIdentifier.flatMap {
        (UserDefaults.standard.persistentDomain(forName: $0)?["AppleLanguages"] as? [String])?.first
    }.map(AppLanguage.init(rawValue:)) ?? .system
    @State private var pendingLanguage: AppLanguage?
    @ObservedObject var coordinator = BoringViewCoordinator.shared

    @Default(.displayMode) var displayMode

    private let appLanguages = AppLanguage.allCases

    var body: some View {
        Form {
            Section {
                Toggle(isOn: Binding(
                    get: { Defaults[.menubarIcon] },
                    set: { Defaults[.menubarIcon] = $0 }
                )) {
                    Text("Show menu bar icon")
                }
                .tint(.effectiveAccent)
                LaunchAtLogin.Toggle {
                    Text("Launch at login")
                }
                Picker("Language", selection: Binding(
                    get: { pendingLanguage ?? appLanguage },
                    set: { pendingLanguage = $0 == appLanguage ? nil : $0 }
                )) {
                    ForEach(appLanguages) { language in
                        Text(language.displayName).tag(language)
                    }
                    if !appLanguages.contains(appLanguage) {
                        Text(appLanguage.displayName).tag(appLanguage)
                    }
                }
            } header: {
                Text("App")
            }

            Section {
                Picker("Display behavior", selection: $displayMode) {
                    ForEach(DisplayMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }

                Picker("Preferred display", selection: $coordinator.preferredScreenUUID) {
                    ForEach(screens, id: \.uuid) { screen in
                        Text(screen.name).tag(screen.uuid as String?)
                    }
                }
                .onChange(of: NSScreen.screens) {
                    screens = NSScreen.screens.compactMap { screen in
                        guard let uuid = screen.displayUUID else { return nil }
                        return (uuid, screen.localizedName)
                    }
                }
                .disabled(displayMode == .activeDisplay || displayMode == .allDisplays)
            } header: {
                Text("Displays")
            }
        }
        .toolbar {
            Button("Quit app") {
                NSApp.terminate(self)
            }
            .controlSize(.extraLarge)
        }
        .accentColor(.effectiveAccent)
        .navigationTitle("General")
        .alert("Restart to apply language", isPresented: Binding(
            get: { pendingLanguage != nil },
            set: { if !$0 { pendingLanguage = nil } }
        ), presenting: pendingLanguage) { language in
            Button("Cancel", role: .cancel) {}
            Button("Restart Now") {
                Defaults[.appLanguage] = language
                language.applyAppleLanguagesOverride()
                appLanguage = language
                pendingLanguage = nil
                ApplicationRelauncher.restart(at: Bundle.main.bundleURL, reopenSettings: true)
            }
        } message: { _ in
            Text("Changing the app language requires restarting Boring Notch.")
        }
    }
}

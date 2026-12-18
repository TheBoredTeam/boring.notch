//
//  ApplicationRelauncher.swift
//  boringNotch
//
//  Created by Corentin132 on 03/10/2025.
//

import AppKit

enum ApplicationRelauncher {
    private static let reopenSettingsKey = "reopenSettingsAfterRestart"

    static func consumeReopenSettingsRequest() -> Bool {
        let defaults = UserDefaults.standard
        guard defaults.bool(forKey: reopenSettingsKey) else { return false }
        defaults.removeObject(forKey: reopenSettingsKey)
        return true
    }

    @MainActor
    static func restart(reopenSettings: Bool = false) {
        let workspace = NSWorkspace.shared

        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = true

        if reopenSettings {
            UserDefaults.standard.set(true, forKey: reopenSettingsKey)
        }

        workspace.openApplication(at: Bundle.main.bundleURL, configuration: configuration) { _, error in
            DispatchQueue.main.async {
                if let error {
                    if reopenSettings {
                        UserDefaults.standard.removeObject(forKey: reopenSettingsKey)
                    }
                    NSApplication.shared.presentError(error)
                } else {
                    NSApplication.shared.terminate(nil)
                }
            }
        }
    }
}

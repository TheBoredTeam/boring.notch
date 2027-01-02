//
//  ApplicationRelauncher.swift
//  boringNotch
//
//  Created by Corentin132 on 03/10/2025.
//

import AppKit

@MainActor
enum ApplicationRelauncher {
    private static let reopenSettingsKey = "reopenSettingsAfterRestart"

    static func consumeReopenSettingsRequest() -> Bool {
        let defaults = UserDefaults.standard
        guard defaults.bool(forKey: reopenSettingsKey) else { return false }
        defaults.removeObject(forKey: reopenSettingsKey)
        return true
    }

    static func restart(
        at appURL: URL? = nil,
        reopenSettings: Bool = false,
        beforeTerminate: (() -> Void)? = nil
    ) {
        let workspace = NSWorkspace.shared
        let applicationURL: URL

        if let appURL {
            applicationURL = appURL
        } else {
            guard let bundleIdentifier = Bundle.main.bundleIdentifier,
                  let registeredURL = workspace.urlForApplication(withBundleIdentifier: bundleIdentifier)
            else { return }
            applicationURL = registeredURL
        }

        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = true

        if reopenSettings {
            UserDefaults.standard.set(true, forKey: reopenSettingsKey)
            UserDefaults.standard.synchronize()
        }

        workspace.openApplication(at: applicationURL, configuration: configuration) { _, error in
            Task { @MainActor in
                if let error {
                    NSLog("Failed to relaunch Boring Notch at %@: %@", applicationURL.path, error.localizedDescription)
                    if reopenSettings {
                        UserDefaults.standard.removeObject(forKey: reopenSettingsKey)
                        NSApplication.shared.presentError(error)
                    }
                    return
                }

                workspace.noteFileSystemChanged(applicationURL.deletingLastPathComponent().path)
                beforeTerminate?()
                NSApplication.shared.terminate(nil)
            }
        }
    }
}

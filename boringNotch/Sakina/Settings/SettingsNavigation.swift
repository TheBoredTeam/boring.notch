import SwiftUI

@MainActor
final class SettingsNavigation: ObservableObject {
    static let shared = SettingsNavigation()

    @Published var selectedTab = "General"

    func showPrayerSettings() {
        selectedTab = "Prayer"
        SettingsWindowController.shared.showWindow()
    }
}

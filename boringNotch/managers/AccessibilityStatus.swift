//
//  AccessibilityStatus.swift
//  boringNotch
//
//  Whether macOS lets the notch use Accessibility, kept current while the app runs.
//

import AppKit
import SwiftUI

@MainActor
final class AccessibilityStatus: ObservableObject {
    static let shared = AccessibilityStatus()

    @Published private(set) var isGranted = false
    private var observer: NSObjectProtocol?

    private init() {
        observer = NotificationCenter.default.addObserver(
            forName: .accessibilityAuthorizationChanged, object: nil, queue: .main
        ) { _ in Task { @MainActor in await AccessibilityStatus.shared.check() } }
        Task { await check() }
    }

    /// macOS doesn't announce changes, so views that depend on access call this while they are showing.
    func check() async {
        let granted = await XPCHelperClient.shared.isAccessibilityAuthorized()
        if granted != isGranted { isGranted = granted }
    }

    func request() {
        XPCHelperClient.shared.requestAccessibilityAuthorization()
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") else { return }
        NSWorkspace.shared.open(url)
    }
}

struct AccessibilityRow: View {
    let purpose: String
    @ObservedObject private var accessibility = AccessibilityStatus.shared

    var body: some View {
        if accessibility.isGranted {
            ConnectionRow(state: .on, title: "Accessibility", detail: "Access is on.") { EmptyView() }
        } else {
            ConnectionRow(
                state: .warning, title: "Accessibility",
                detail: "\(purpose) If the notch is already switched on in System Settings, remove it from the list with the minus button and add it again."
            ) {
                Button("Open System Settings", action: accessibility.request)
            }
        }
    }
}

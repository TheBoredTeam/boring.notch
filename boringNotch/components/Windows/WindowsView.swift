//
//  WindowsView.swift
//  boringNotch
//
//  The Windows tab and its settings.
//

import Defaults
import KeyboardShortcuts
import SwiftUI

struct WindowsView: View {
    @ObservedObject private var manager = WindowManager.shared
    @ObservedObject private var accessibility = AccessibilityStatus.shared
    @EnvironmentObject private var vm: BoringViewModel

    var body: some View {
        Group {
            if !accessibility.isGranted {
                message("The notch needs Accessibility access to show your windows.", button: "Open System Settings", action: accessibility.request)
            } else if manager.windows.isEmpty {
                if manager.hasLoaded { message("No open windows") } else { ProgressView().controlSize(.small) }
            } else {
                list
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task {
            while !Task.isCancelled {
                await accessibility.check()
                await manager.refresh()
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    private var list: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 2) {
                ForEach(manager.windows) { window in
                    WindowCard(window: window, size: CGSize(width: 140, height: 84), onAction: { act($0, on: window) }) {
                        act(.focus, on: window)
                    }
                    .transition(.scale(scale: 0.85).combined(with: .opacity))
                }
            }
            .animation(Motion.tab, value: manager.windows.map(\.id))
        }
        .overlay(alignment: .bottomTrailing) {
            if !manager.canCaptureScreen {
                Button("Show window pictures") { manager.requestScreenCapture() }
                    .buttonStyle(.plain)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 9)
                    .frame(height: 20)
                    .background(Capsule().fill(Color.effectiveAccent))
                    .help("Needs Screen Recording access")
            }
        }
    }

    private func act(_ action: WindowAction, on window: AppWindow) {
        manager.perform(action, on: window)
        if action == .focus { withAnimation(StandardAnimations.close) { vm.close() } }
    }

    private func message(_ text: String, button: String? = nil, action: @escaping () -> Void = {}) -> some View {
        VStack(spacing: 10) {
            Text(text).font(.headline).foregroundStyle(.white)
            if let button {
                Button(button, action: action)
                    .buttonStyle(.plain)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 14)
                    .frame(height: 26)
                    .background(Capsule().fill(.white))
            }
        }
    }
}

struct WindowsSettings: View {
    @ObservedObject private var manager = WindowManager.shared
    @ObservedObject private var accessibility = AccessibilityStatus.shared
    @Default(.dockPreviewDelay) private var delay
    @Default(.dockPreviews) private var dockPreviews
    @Default(.windowSwitcher) private var windowSwitcher
    @Default(.pauseForDockDoor) private var pauseForDockDoor

    var body: some View {
        Form {
            Section {
                AccessibilityRow(purpose: "Needed to list, open and close windows.")
                if manager.canCaptureScreen {
                    ConnectionRow(state: .on, title: "Screen Recording", detail: "Window pictures are on.") { EmptyView() }
                } else {
                    ConnectionRow(
                        state: .off, title: "Screen Recording",
                        detail: "Optional. Without it you see app icons, not pictures of your windows. Reopen the notch after allowing it."
                    ) {
                        Button("Allow") { manager.requestScreenCapture() }
                    }
                }
            } header: {
                Text("Access")
            }
            Section {
                if manager.isDockDoorRunning && pauseForDockDoor {
                    ConnectionRow(
                        state: .warning, title: "Paused while DockDoor is open",
                        detail: "Quit DockDoor and these start working right away."
                    ) { EmptyView() }
                }
                Defaults.Toggle(key: .pauseForDockDoor) { Text("Pause while DockDoor is open") }
                Defaults.Toggle(key: .dockPreviews) { Text("Show previews when pointing at the Dock") }
                Slider(value: $delay, in: 0...1, step: 0.1) {
                    Text("Delay: \(delay, format: .number.precision(.fractionLength(1))) s")
                }
                .disabled(!dockPreviews)
                Defaults.Toggle(key: .commandTabPreviews) { Text("Show previews in Command-Tab") }
                Defaults.Toggle(key: .windowSwitcher) { Text("Window switcher") }
                KeyboardShortcuts.Recorder("Next window:", name: .switchWindows)
                    .disabled(!windowSwitcher)
                KeyboardShortcuts.Recorder("Previous window:", name: .switchWindowsBackwards)
                    .disabled(!windowSwitcher)
            } header: {
                Text("Dock and switching")
            }
            Section {
                Defaults.Toggle(key: .showWindowsTab) { Text("Show Windows tab") }
            } header: {
                Text("Notch")
            }
        }
        .accentColor(.effectiveAccent)
        .navigationTitle("Windows")
        .task {
            while !Task.isCancelled {
                manager.checkScreenCapture()
                await accessibility.check()
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }
}

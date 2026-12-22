//
//  AwakeView.swift
//  boringNotch
//
//  Amphetamine's controls: a tab, a row of buttons for the home screen, and settings.
//

import Defaults
import SwiftUI

/// Height the home screen gains for the button row, including the gap above it.
let homeAwakeButtonsHeight: CGFloat = 36

// MARK: - Tab

struct AwakeView: View {
    @ObservedObject private var amphetamine = AmphetamineManager.shared

    private let lengths: [(label: String, minutes: Int)] = [
        ("15 min", 15), ("30 min", 30), ("1 hour", 60), ("2 hours", 120), ("4 hours", 240),
    ]

    var body: some View {
        VStack(spacing: 12) {
            if amphetamine.access == .denied {
                AwakeAccessDenied()
            } else {
                heading
                HStack(spacing: 8) {
                    ForEach(lengths, id: \.minutes) { length in
                        AwakePill(title: length.label) { amphetamine.start(minutes: length.minutes) }
                    }
                    AwakePill(title: "No limit", icon: "infinity", isOn: amphetamine.session == .untilStopped) {
                        amphetamine.start()
                    }
                }
                HStack(spacing: 8) {
                    AwakePill(
                        title: "Let screen turn off", icon: "moon.fill", isOn: amphetamine.displaySleepAllowed,
                        help: "Your Mac stays awake but the screen can sleep"
                    ) { amphetamine.setDisplaySleepAllowed(!amphetamine.displaySleepAllowed) }
                    AwakePill(
                        title: "Awake with lid closed", icon: "laptopcomputer", isOn: amphetamine.staysAwakeWithLidClosed,
                        help: "Amphetamine may ask you to confirm this"
                    ) { amphetamine.setStaysAwakeWithLidClosed(!amphetamine.staysAwakeWithLidClosed) }
                }
            }
        }
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .keepsAmphetamineCurrent()
    }

    private var heading: some View {
        HStack(spacing: 6) {
            Image(systemName: "pill.fill")
                .foregroundStyle(amphetamine.isAwake ? Color.effectiveAccent : .gray)
            Text(amphetamine.isAwake ? "Keeping your Mac awake" : "Your Mac can sleep")
                .foregroundStyle(.white)
            Spacer()
            AwakeTimeLeft(session: amphetamine.session)
                .foregroundStyle(.gray)
            if amphetamine.isAwake {
                Button("Stop") { amphetamine.stop() }
                    .buttonStyle(.plain)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 12)
                    .frame(height: 22)
                    .background(Capsule().fill(.white))
            }
        }
        .font(.headline)
        .frame(height: 22)
    }
}

private struct AwakeAccessDenied: View {
    var body: some View {
        VStack(spacing: 10) {
            Text("The notch isn't allowed to control Amphetamine.")
                .font(.headline)
                .foregroundStyle(.white)
            AwakePill(title: "Allow it in System Settings", icon: "gear", action: openAutomationSettings)
                .frame(width: 230)
        }
    }
}

@MainActor private func openAutomationSettings() {
    guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation") else { return }
    NSWorkspace.shared.open(url)
}

// MARK: - Home

struct HomeAwakeButtons: View {
    @ObservedObject private var amphetamine = AmphetamineManager.shared
    @ObservedObject private var coordinator = BoringViewCoordinator.shared

    static var isShown: Bool { Defaults[.showHomeAwakeButtons] && AmphetamineManager.shared.isInstalled }

    var body: some View {
        HStack(spacing: 8) {
            AwakePill(
                title: amphetamine.isAwake ? "Awake" : "Stay awake", icon: "pill.fill", isOn: amphetamine.isAwake,
                session: amphetamine.session,
                help: amphetamine.isAwake ? "Let your Mac sleep again" : "Keep your Mac awake until you stop it"
            ) { ifAllowed { amphetamine.toggle() } }
            AwakePill(title: "30 min", icon: "timer", help: "Keep your Mac awake for 30 minutes") {
                ifAllowed { amphetamine.start(minutes: 30) }
            }
            AwakePill(title: "1 hour", icon: "timer", help: "Keep your Mac awake for 1 hour") {
                ifAllowed { amphetamine.start(minutes: 60) }
            }
        }
        .keepsAmphetamineCurrent()
    }

    /// The tab explains what to do when macOS blocks the notch.
    private func ifAllowed(_ action: () -> Void) {
        if amphetamine.access == .denied {
            coordinator.show(.awake)
        } else {
            action()
        }
    }
}

// MARK: - Parts

private struct AwakePill: View {
    let title: String
    var icon: String?
    var isOn = false
    var session = AmphetamineManager.Session.off
    var help = ""
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let icon { Image(systemName: icon) }
                Text(title)
                AwakeTimeLeft(session: session, isShort: true)
            }
            .font(.caption.weight(.medium))
            .lineLimit(1)
            .foregroundStyle(isOn ? .white : .gray)
            .frame(maxWidth: .infinity)
            .frame(height: 26)
            .background(
                Capsule().fill(isOn ? Color.effectiveAccent.opacity(isHovering ? 0.85 : 0.7) : .white.opacity(isHovering ? 0.16 : 0.08))
            )
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .help(help)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

private struct AwakeTimeLeft: View {
    let session: AmphetamineManager.Session
    var isShort = false

    var body: some View {
        switch session {
        case .off: EmptyView()
        case .untilStopped: if !isShort { Text("Until you stop it") }
        case .automatic: if !isShort { Text("Started by Amphetamine") }
        case .until(let end):
            TimelineView(.periodic(from: .now, by: 1)) { context in
                let left = Duration.seconds(max(0, end.timeIntervalSince(context.date).rounded()))
                Text(left.formatted(.time(pattern: left >= .seconds(3600) ? .hourMinuteSecond : .minuteSecond)))
                    .monospacedDigit()
            }
        }
    }
}

private extension View {
    /// Picks up sessions started or stopped in Amphetamine itself while the view is showing.
    func keepsAmphetamineCurrent() -> some View {
        task {
            while !Task.isCancelled {
                await AmphetamineManager.shared.refresh()
                try? await Task.sleep(for: .seconds(5))
            }
        }
    }
}

// MARK: - Settings

struct AwakeSettings: View {
    @ObservedObject private var amphetamine = AmphetamineManager.shared

    var body: some View {
        Form {
            Section {
                status
            } header: {
                Text("Amphetamine")
            }
            Section {
                Defaults.Toggle(key: .showAwakeTab) {
                    Text("Show Amphetamine tab")
                }
                Defaults.Toggle(key: .showHomeAwakeButtons) {
                    Text("Show buttons on Home")
                }
            }
            .disabled(!amphetamine.isInstalled)
        }
        .accentColor(.effectiveAccent)
        .navigationTitle("Amphetamine")
        .keepsAmphetamineCurrent()
    }

    @ViewBuilder private var status: some View {
        if !amphetamine.isInstalled {
            ConnectionRow(state: .off, title: "Not installed", detail: "Get Amphetamine from the Mac App Store to use these controls.") { EmptyView() }
        } else {
            switch amphetamine.access {
            case .allowed:
                ConnectionRow(state: .on, title: "Connected", detail: amphetamine.isAwake ? "Keeping your Mac awake" : "Your Mac can sleep") { EmptyView() }
            case .notAsked:
                ConnectionRow(state: .off, title: "Not connected yet", detail: "macOS will ask if the notch may control Amphetamine.") {
                    Button("Connect") { amphetamine.connect() }
                }
            case .denied:
                ConnectionRow(state: .warning, title: "Access is turned off", detail: "Turn on Amphetamine for the notch under Automation.") {
                    Button("Open Settings", action: openAutomationSettings)
                }
            }
        }
    }
}

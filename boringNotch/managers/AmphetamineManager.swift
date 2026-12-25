//
//  AmphetamineManager.swift
//  boringNotch
//
//  Controls the Amphetamine app through its AppleScript commands.
//

import AppKit

@MainActor
final class AmphetamineManager: ObservableObject {
    static let shared = AmphetamineManager()
    nonisolated static let bundleID = "com.if.Amphetamine"

    enum Session: Equatable {
        case off
        case untilStopped
        case until(Date)
        /// Started by one of Amphetamine's own rules: a trigger, a running app or a date.
        case automatic
    }

    enum Access {
        case allowed, notAsked, denied
    }

    @Published private(set) var isInstalled = false
    @Published private(set) var access = Access.notAsked
    @Published private(set) var session = Session.off
    /// These two describe the current session, or Amphetamine's defaults when there is none.
    @Published private(set) var displaySleepAllowed = false
    @Published private(set) var staysAwakeWithLidClosed = false

    private var lastCommand: Task<Void, Never>?
    private var waiting = 0

    private init() {
        isInstalled = NSWorkspace.shared.urlForApplication(withBundleIdentifier: Self.bundleID) != nil
    }

    var isAwake: Bool { session != .off }

    // MARK: - Commands

    /// Starts a session, replacing any other. Without minutes it runs until stopped.
    func start(minutes: Int? = nil) {
        let length = minutes.map { "duration:\($0), interval:minutes" } ?? "duration:0, interval:0"
        send("start new session with options {\(length), displaySleepAllowed:(display sleep allowed)}")
    }

    func stop() { send("end session") }

    func toggle() { isAwake ? stop() : start() }

    func setDisplaySleepAllowed(_ allowed: Bool) {
        send(allowed ? "allow display sleep" : "prevent display sleep")
    }

    func setStaysAwakeWithLidClosed(_ stays: Bool) {
        send(stays ? "enable closed display mode" : "disable closed display mode")
    }

    /// Asks macOS for permission, if it hasn't been given yet, by reading Amphetamine's state.
    func connect() { send("") }

    /// Reads the current state without ever launching Amphetamine or asking for permission.
    func refresh() async {
        isInstalled = NSWorkspace.shared.urlForApplication(withBundleIdentifier: Self.bundleID) != nil
        guard waiting == 0 else { return }
        guard !NSRunningApplication.runningApplications(withBundleIdentifier: Self.bundleID).isEmpty else {
            session = .off
            return
        }
        access = await Self.currentAccess()
        if access == .allowed, waiting == 0 { await send("").value }
    }

    /// Commands run one at a time, in the order they were given.
    @discardableResult
    private func send(_ command: String) -> Task<Void, Never> {
        waiting += 1
        let previous = lastCommand
        let task = Task {
            await previous?.value
            await run(command)
            waiting -= 1
        }
        lastCommand = task
        return task
    }

    private func run(_ command: String) async {
        do {
            let reply = try await AppleScriptHelper.execute("""
                tell application id "\(Self.bundleID)"
                    \(command)
                    return {session is active, session time remaining, display sleep allowed, closed display mode enabled}
                end tell
                """)
            access = .allowed
            guard let isActive = reply?.atIndex(1), let remaining = reply?.atIndex(2),
                  let displaySleep = reply?.atIndex(3), let lidClosed = reply?.atIndex(4) else { return }
            update(isActive: isActive.booleanValue, remaining: Int(remaining.int32Value))
            displaySleepAllowed = displaySleep.booleanValue
            staysAwakeWithLidClosed = lidClosed.booleanValue
        } catch {
            let code = (error as NSError).userInfo[NSAppleScript.errorNumber] as? Int
            if code == Int(errAEEventNotPermitted) {
                access = .denied
            } else {
                Log.app.error("Amphetamine: \(error.localizedDescription)")
            }
        }
    }

    private func update(isActive: Bool, remaining: Int) {
        guard isActive else { session = .off; return }
        switch remaining {
        case 0: session = .untilStopped
        case 1...:
            let end = Date().addingTimeInterval(TimeInterval(remaining))
            // Amphetamine reports whole seconds; don't let the countdown jump back and forth.
            if case .until(let known) = session, abs(known.timeIntervalSince(end)) < 2 { return }
            session = .until(end)
        default: session = .automatic
        }
    }

    private nonisolated static func currentAccess() async -> Access {
        await Task.detached {
            let target = NSAppleEventDescriptor(bundleIdentifier: bundleID)
            switch AEDeterminePermissionToAutomateTarget(target.aeDesc, typeWildCard, typeWildCard, false) {
            case noErr: return .allowed
            case OSStatus(errAEEventNotPermitted): return .denied
            default: return .notAsked
            }
        }.value
    }
}

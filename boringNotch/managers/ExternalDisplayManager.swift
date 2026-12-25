//
//  ExternalDisplayManager.swift
//  boringNotch
//
//  Hardware brightness of external displays, read and written through the XPC helper.
//

import AppKit
import SwiftUI

struct ExternalDisplay: Identifiable, Equatable {
    let id: CGDirectDisplayID
    var name: String
    var brightness: Double
}

@MainActor
final class ExternalDisplayManager: ObservableObject {
    static let shared = ExternalDisplayManager()

    /// External displays that answer brightness commands.
    @Published private(set) var displays: [ExternalDisplay] = []

    private let client = XPCHelperClient.shared
    private var refreshTask: Task<Void, Never>?
    private var writers: [CGDirectDisplayID: Task<Void, Never>] = [:]
    private var targets: [CGDirectDisplayID: Double] = [:]
    private var lastEdit: [CGDirectDisplayID: Date] = [:]
    private var observers: [Any] = []
    private var retry: Task<Void, Never>?

    private init() {
        observers.append(NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                // A display that was just connected needs a moment before it answers.
                self?.dropDisconnected()
                self?.refresh(after: .seconds(1.5))
            }
        })
        observers.append(NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.refresh(after: .seconds(3)) }
        })
        refresh()
    }

    /// Re-reads every display, picking up changes made with the monitor's own buttons.
    func refresh(after delay: Duration = .zero, attempt: Int = 0) {
        refreshTask?.cancel()
        retry?.cancel()
        refreshTask = Task { [weak self] in
            if delay > .zero { try? await Task.sleep(for: delay) }
            guard !Task.isCancelled else { return }
            await self?.reload(attempt: attempt)
        }
    }

    func setBrightness(_ value: Double, for id: CGDirectDisplayID) {
        guard let index = displays.firstIndex(where: { $0.id == id }) else { return }
        let clamped = min(max(value, 0), 1)
        displays[index].brightness = clamped
        lastEdit[id] = Date()
        targets[id] = clamped
        guard writers[id] == nil else { return }

        // One write at a time, always the newest value: a drag outruns what the display can take.
        writers[id] = Task { [weak self] in
            var succeeded = true
            while let self, let target = self.targets.removeValue(forKey: id) {
                succeeded = await self.client.setExternalDisplayBrightness(Float(target), displayID: id)
            }
            self?.writers[id] = nil
            if !succeeded {
                self?.lastEdit[id] = nil
                self?.refresh()
            }
        }
    }

    /// Hides the controls as soon as a display is unplugged, without waiting for the others to answer.
    private func dropDisconnected() {
        let connected = Set(Self.externalScreens().map(\.0))
        if displays.contains(where: { !connected.contains($0.id) }) {
            withAnimation(Motion.tab) { displays.removeAll { !connected.contains($0.id) } }
        }
    }

    private func reload(attempt: Int) async {
        let started = Date()
        var isMissingAnswer = false
        var found: [ExternalDisplay] = []
        for (id, name) in Self.externalScreens() {
            let level = await client.externalDisplayBrightness(displayID: id)
            guard !Task.isCancelled else { return }
            let known = displays.first { $0.id == id }
            let isEditing = writers[id] != nil || (lastEdit[id] ?? .distantPast) > started
            if let known, isEditing || level == nil {
                found.append(ExternalDisplay(id: id, name: name, brightness: known.brightness))
            } else if let level {
                found.append(ExternalDisplay(id: id, name: name, brightness: Double(level)))
            } else {
                isMissingAnswer = true
            }
        }
        if found.map(\.id) != displays.map(\.id) {
            withAnimation(Motion.tab) { displays = found }
        } else if found != displays {
            displays = found
        }
        // Monitors often ignore the first question after connecting or waking; one missed answer isn't a no.
        if isMissingAnswer, attempt < 4 {
            retry = Task { [weak self] in
                try? await Task.sleep(for: .seconds(2 << attempt))
                guard !Task.isCancelled else { return }
                self?.refresh(attempt: attempt + 1)
            }
        }
    }

    /// Asks for every connected display, since a mirrored one has no NSScreen of its own.
    private static func externalScreens() -> [(CGDirectDisplayID, String)] {
        var count: UInt32 = 0
        CGGetOnlineDisplayList(0, nil, &count)
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        CGGetOnlineDisplayList(count, &ids, &count)
        let names = NSScreen.screens.reduce(into: [CGDirectDisplayID: String]()) { names, screen in
            guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else { return }
            names[number.uint32Value] = screen.localizedName
        }
        return ids.prefix(Int(count)).filter { CGDisplayIsBuiltin($0) == 0 }.map { ($0, names[$0] ?? "External display") }
    }
}

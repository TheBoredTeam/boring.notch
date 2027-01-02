//
//  BoringNotchSkyLightWindow.swift
//  boringNotch
//
//  Created by Alexander on 2025-10-20.
//

import Cocoa
import SkyLightWindow
import Defaults
import Combine

extension SkyLightOperator {
    func undelegateWindow(_ window: NSWindow) {
        typealias F_SLSRemoveWindowsFromSpaces = @convention(c) (Int32, CFArray, CFArray) -> Int32

        let handler = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/Versions/A/SkyLight", RTLD_NOW)
        guard let SLSRemoveWindowsFromSpaces = unsafeBitCast(
            dlsym(handler, "SLSRemoveWindowsFromSpaces"),
            to: F_SLSRemoveWindowsFromSpaces?.self
        ) else {
            return
        }

        // Remove the window from the SkyLight space
        _ = SLSRemoveWindowsFromSpaces(
            connection,
            [window.windowNumber] as CFArray,
            [space] as CFArray
        )
    }
}

class BoringNotchSkyLightWindow: NSPanel {
    private var isSkyLightEnabled: Bool = false

    override init(
        contentRect: NSRect,
        styleMask: NSWindow.StyleMask,
        backing: NSWindow.BackingStoreType,
        defer flag: Bool
    ) {
        super.init(
            contentRect: contentRect,
            styleMask: styleMask,
            backing: backing,
            defer: flag
        )

        configureWindow()
        setupObservers()
        followPointer()
    }

    private func configureWindow() {
        isFloatingPanel = true
        isOpaque = false
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        backgroundColor = .clear
        isMovable = false
        level = .mainMenu + 3
        hasShadow = false
        isReleasedWhenClosed = false

        // Force dark appearance regardless of system setting
        appearance = NSAppearance(named: .darkAqua)

        updateCollectionBehavior()

        // Apply initial sharing type setting
        updateSharingType()
    }

    private func setupObservers() {
        // Listen for changes to the hideFromScreenRecording setting
        Defaults.publisher(.hideFromScreenRecording)
            .sink { [weak self] _ in
                self?.updateSharingType()
            }
            .store(in: &observers)

        Defaults.publisher(.hideNonNotchedFromMissionControl)
            .sink { [weak self] _ in
                self?.updateCollectionBehavior()
            }
            .store(in: &observers)

        NotificationCenter.default.publisher(for: NSWindow.didChangeScreenNotification, object: self)
            .sink { [weak self] _ in
                self?.updateCollectionBehavior()
            }
            .store(in: &observers)

        NotificationCenter.default.publisher(for: NSWindow.willCloseNotification, object: self)
            .sink { [weak self] _ in
                self?.cleanupObservers()
            }
            .store(in: &observers)
    }

    private func updateCollectionBehavior() {
        var newBehavior: NSWindow.CollectionBehavior = [
            .fullScreenAuxiliary,
            .stationary,
            .canJoinAllSpaces,
            .ignoresCycle
        ]

        let hasNotch = (self.screen?.safeAreaInsets.top ?? 0) > 0

        if Defaults[.hideNonNotchedFromMissionControl] && !hasNotch {
            newBehavior.insert(.transient)
        }

        collectionBehavior = newBehavior
    }

    private func updateSharingType() {
        if Defaults[.hideFromScreenRecording] {
            sharingType = .none
        } else {
            sharingType = .readWrite
        }
    }

    func enableSkyLight() {
        if !isSkyLightEnabled {
            SkyLightOperator.shared.delegateWindow(self)
            isSkyLightEnabled = true
        }
    }

    func disableSkyLight() {
        if isSkyLightEnabled {
            SkyLightOperator.shared.undelegateWindow(self)
            isSkyLightEnabled = false
        }
    }

    private var observers: Set<AnyCancellable> = []

    private func cleanupObservers() {
        Task { @MainActor in
            self.observers.forEach { $0.cancel() }
            self.observers.removeAll()
            self.stopFollowingPointer()
        }
    }

    /// False by default so a click on the notch never activates the app or
    /// steals focus from whatever is frontmost — load-bearing for every
    /// normal interaction (hover-to-open, music controls, OSD). A text field
    /// needs this flipped on for the moment it's actually being typed into,
    /// and back off the instant it isn't — never left permanently true.
    ///
    /// This is the window class actually instantiated for the notch
    /// (createBoringNotchWindow uses BoringNotchSkyLightWindow, not the
    /// separate, unused BoringNotchWindow class) — an earlier fix targeted
    /// that unused class and silently did nothing.
    var wantsKeyForTextInput = false {
        didSet {
            guard wantsKeyForTextInput != oldValue else { return }
            if wantsKeyForTextInput {
                makeKey()
            }
        }
    }

    override var canBecomeKey: Bool { wantsKeyForTextInput }
    override var canBecomeMain: Bool { false }

    // MARK: - Pointer

    private var pointerMonitor: Any?
    private var pointerTimer: Timer?
    /// Where the pointer was in the last mouse event that reached the app.
    private var heardPointer = NSPoint.zero
    /// Where the pointer was when `lookForPointer()` last checked.
    private var seenPointer = NSPoint.zero

    /// While the Dock previews watch the pointer everywhere (`WindowOverlays`), macOS drops
    /// most mouse-moved events for the app's own windows, sometimes even the last one.
    /// SwiftUI's `onHover` then never learns that the pointer came to rest on the notch, or
    /// left it, until the pointer moves again.
    ///
    /// So while the pointer moves near the notch, compare its real position with the last
    /// event, and pass a mouse-moved event to the content view if they differ.
    private func followPointer() {
        pointerMonitor = NSEvent.addLocalMonitorForEvents(
            matching: [.mouseMoved, .mouseEntered, .mouseExited]
        ) { [weak self] event in
            guard let self else { return event }
            self.heardPointer = event.window?.convertPoint(toScreen: event.locationInWindow) ?? event.locationInWindow
            if self.pointerTimer == nil && self.isNear(self.heardPointer) {
                self.pointerTimer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] _ in
                    MainActor.assumeIsolated { self?.lookForPointer() }
                }
            }
            return event
        }
    }

    private func stopFollowingPointer() {
        if let pointerMonitor {
            NSEvent.removeMonitor(pointerMonitor)
        }
        pointerMonitor = nil
        pointerTimer?.invalidate()
        pointerTimer = nil
    }

    private func lookForPointer() {
        let pointer = NSEvent.mouseLocation
        let isResting = pointer.isNextTo(seenPointer)
        seenPointer = pointer

        if !pointer.isNextTo(heardPointer) {
            // Leave drags alone, they have their own events.
            guard NSEvent.pressedMouseButtons == 0 else { return }
            heardPointer = pointer
            if let event = NSEvent.mouseEvent(
                with: .mouseMoved,
                location: convertPoint(fromScreen: pointer),
                modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: windowNumber,
                context: nil,
                eventNumber: 0,
                clickCount: 0,
                pressure: 0
            ) {
                contentView?.mouseMoved(with: event)
            }
        }

        if isResting || !isNear(pointer) {
            pointerTimer?.invalidate()
            pointerTimer = nil
        }
    }

    /// Slightly larger than the window, because a pointer at the very top of the screen
    /// is just outside its frame.
    private func isNear(_ point: NSPoint) -> Bool {
        frame.insetBy(dx: -2, dy: -2).contains(point)
    }
}

private extension NSPoint {
    func isNextTo(_ other: NSPoint) -> Bool {
        abs(x - other.x) < 1 && abs(y - other.y) < 1
    }
}

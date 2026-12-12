//
//  NotchAvoidanceController.swift
//  boringNotch
//
//  Keeps the notch, which is drawn wider than it is for live activities, off the menu bar items
//  that macOS 27 folds away beside it, and uncovers what it's drawn over when the pointer comes in
//  from there. See `NotchAvoidance` for the rules.
//

import AppKit
import Combine
import Defaults
import OSLog
import SwiftUI

@MainActor
final class NotchAvoidanceController: ObservableObject {
    static let shared = NotchAvoidanceController()

    /// macOS folds menu bar items away beside the notch since version 27.
    static var isSupported: Bool {
        if #available(macOS 27.0, *) {
            return true
        }
        return false
    }

    /// Whether the Accessibility permission, which it takes to see the menu bar, is granted.
    @Published private(set) var isAuthorized = false

    /// The screens whose notch is drawn no wider than it is.
    @Published private var narrowScreens = Set<String>()

    private let logger = os.Logger(subsystem: Bundle.main.bundleIdentifier ?? "", category: "NotchAvoidance")
    private var lastDecisions = [String: String]()
    private var lastReadStatus = ""

    private var surroundings = [String: NotchSurroundings]()
    private var avoidances = [String: NotchAvoidance]()
    private var measuredWidths = [String: CGFloat]()
    private var pointers = [String: NotchPointer]()

    /// The side each screen's notch uncovers.
    @Published private var revealedSides = [String: NotchSide]()

    /// Until when a side stays uncovered after the pointer has left it.
    private var revealedUntil = [String: Date]()
    private var pointerTask: Task<Void, Never>?
    private var pollTask: Task<Void, Never>?
    private var clickMonitor: Any?
    private var cancellables = Set<AnyCancellable>()

    /// While this lies in the future, the bar may be moving, and is looked at more often.
    private var busyUntil = Date.distantPast

    private init() { }

    func isNarrow(screenUUID: String?) -> Bool {
        screenUUID.map(narrowScreens.contains) ?? false
    }

    /// The side on which the closed notch is drawn back to the hardware's.
    func revealedSide(screenUUID: String?) -> NotchSide? {
        screenUUID.flatMap { revealedSides[$0] }
    }

    func notchExtents(screenUUID: String?) -> NotchExtents {
        guard let bar = screenUUID.flatMap({ surroundings[$0] }) else {
            return NotchExtents()
        }
        return NotchExtents(left: bar.center - bar.notch.minX, right: bar.notch.maxX - bar.center)
    }

    func isPointerOnNotch(screenUUID: String?) -> Bool {
        screenUUID.flatMap { pointers[$0]?.isOnNotch } ?? false
    }

    /// Keep the actual closed layout width, including its padding. A narrow layout must not
    /// replace it, because we still need the original width to decide when it can return.
    func updateClosedWidth(_ width: CGFloat, screenUUID: String?) {
        guard Self.isSupported, let uuid = screenUUID, width.isFinite, width > 0, !isNarrow(screenUUID: uuid),
              abs((measuredWidths[uuid] ?? 0) - width) > 0.5 else { return }
        measuredWidths[uuid] = width
        apply()
    }

    // MARK: Lifecycle

    func start() {
        guard Self.isSupported else {
            return
        }
        // A click in the menu bar is what folds and unfolds the items.
        clickMonitor = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDown) { [weak self] _ in
            let location = NSEvent.mouseLocation
            guard NSScreen.screens.contains(where: { $0.frame.contains(location) && $0.frame.maxY - location.y <= $0.menuBarHeight }) else {
                return
            }
            MainActor.assumeIsolated {
                self?.lookMoreOften()
            }
        }
        // The wide notch comes and goes with these.
        Publishers.MergeMany(
            MusicManager.shared.objectWillChange.map { _ in () }.eraseToAnyPublisher(),
            SystemNotificationManager.shared.objectWillChange.map { _ in () }.eraseToAnyPublisher(),
            BoringViewCoordinator.shared.objectWillChange.map { _ in () }.eraseToAnyPublisher(),
            // Another application has other menus.
            NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didActivateApplicationNotification)
                .handleEvents(receiveOutput: { [weak self] _ in self?.lookMoreOften() })
                .map { _ in () }.eraseToAnyPublisher(),
            NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)
                // Another resolution has the notch, and everything beside it, somewhere else.
                .handleEvents(receiveOutput: { [weak self] _ in self?.lookMoreOften() })
                .map { _ in () }.eraseToAnyPublisher()
        )
        .throttle(for: 0.2, scheduler: DispatchQueue.main, latest: true)
        .sink { [weak self] in
            MainActor.assumeIsolated {
                self?.apply()
            }
        }
        .store(in: &cancellables)

        pollTask = Task { [weak self] in
            while !Task.isCancelled, let self {
                await self.refresh()
                // In small steps, so that a click doesn't have to wait for a long one.
                let deadline = Date(timeIntervalSinceNow: 2)
                repeat {
                    try? await Task.sleep(for: .milliseconds(150))
                } while !Task.isCancelled && Date.now < deadline && Date.now >= self.busyUntil
            }
        }
        pointerTask = Task { [weak self] in
            while !Task.isCancelled, let self {
                let isNear = self.followPointer()
                try? await Task.sleep(for: .milliseconds(isNear ? 30 : 150))
            }
        }
    }

    func stop() {
        pollTask?.cancel()
        pollTask = nil
        pointerTask?.cancel()
        pointerTask = nil
        cancellables.removeAll()
        if let clickMonitor {
            NSEvent.removeMonitor(clickMonitor)
        }
        clickMonitor = nil
    }

    private func lookMoreOften() {
        busyUntil = Date(timeIntervalSinceNow: 2)
    }

    // MARK: Permission

    func requestAuthorization() {
        guard Self.isSupported else { return }
        XPCHelperClient.shared.requestAccessibilityAuthorization()
        // If it's in the list already, but for an earlier build, there's no prompt to see.
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: Reading

    private func refresh() async {
        let isAuthorized = await XPCHelperClient.shared.isAccessibilityAuthorized()
        if self.isAuthorized != isAuthorized {
            logger.notice("Menu bar accessibility authorization: \(isAuthorized, privacy: .public)")
            self.isAuthorized = isAuthorized
        }
        // Asked for once by itself. After that, there's an item in the app's menu for it.
        if !isAuthorized, !Defaults[.didRequestMenuBarAccess] {
            Defaults[.didRequestMenuBarAccess] = true
            XPCHelperClient.shared.requestAccessibilityAuthorization()
        }
        var new = [String: NotchSurroundings]()
        var status = isAuthorized ? "authorized" : "not authorized"
        if isAuthorized {
            let menuOwner = NSWorkspace.shared.menuBarOwningApplication?.processIdentifier ?? 0
            for screen in NSScreen.screens {
                guard let uuid = screen.displayUUID else { status += "; missing screen UUID"; continue }
                guard let notch = screen.notchSpan else { status += "; no hardware notch"; continue }
                guard let bar = await XPCHelperClient.shared.readMenuBar(on: screen.displayBounds, menuOwner: menuOwner) else {
                    status += "; menu bar read failed"
                    continue
                }
                status += "; read \(bar.items.count) items, \(bar.menus.count) menus, overflow \(bar.overflow != nil)"
                new[uuid] = NotchSurroundings(
                    center: screen.frame.width / 2,
                    notch: notch,
                    overflow: bar.overflow,
                    items: bar.items,
                    menus: bar.menus
                )
            }
        }
        if status != lastReadStatus {
            lastReadStatus = status
            logger.notice("Menu bar status: \(status, privacy: .public)")
        }
        guard !Task.isCancelled, new != surroundings else {
            return
        }
        surroundings = new
        apply()
    }

    // MARK: Pointer

    /// Uncovers the side that the pointer comes in from.
    ///
    /// - Returns: Whether the pointer is close enough to a menu bar to be followed closely.
    @discardableResult
    func followPointer() -> Bool {
        guard Self.isSupported else { return false }
        let location = NSEvent.mouseLocation
        var isNear = false
        for (uuid, avoidance) in avoidances {
            guard let screen = NSScreen.screen(withUUID: uuid), let bar = surroundings[uuid] else {
                continue
            }
            // The topmost position of the pointer is the edge itself.
            let depth = screen.frame.maxY - location.y
            let isOnScreen = location.x >= screen.frame.minX && location.x <= screen.frame.maxX && depth >= 0
            isNear = isNear || (isOnScreen && depth < 150)
            pointers[uuid, default: NotchPointer()].move(
                toX: location.x - screen.frame.minX,
                isInBar: isOnScreen && depth < screen.menuBarHeight,
                notch: bar.notch,
                wide: NotchAvoidance.wideSpan(bar, wideWidth: wideWidth(on: uuid)),
                coveredSides: avoidance.coveredSides,
                isNarrow: avoidance.isNarrow
            )
        }
        var new = [String: NotchSide]()
        for (uuid, pointer) in pointers where avoidances[uuid] != nil {
            if let side = pointer.revealedSide {
                new[uuid] = side
                revealedUntil[uuid] = Date(timeIntervalSinceNow: 0.4)
            } else if let side = revealedSides[uuid], !pointer.isOnNotch, let until = revealedUntil[uuid], until > .now {
                // Not at once, for the pointer may only have slipped off.
                new[uuid] = side
            }
        }
        if revealedSides != new {
            revealedSides = new
            let sides = new.values.map { $0 == .left ? "left" : "right" }.joined(separator: ", ")
            logger.notice("Uncovers for the pointer: \(sides.isEmpty ? "nothing" : sides, privacy: .public)")
        }
        return isNear
    }

    // MARK: Applying

    /// How wide the closed notch would like to be: as wide as `ContentView` draws it for music
    /// and the face, or without either.
    private func wideWidth(on screenUUID: String) -> CGFloat {
        if let measured = measuredWidths[screenUUID] { return measured }
        let closed = getClosedNotchSize(screenUUID: screenUUID)
        let music = MusicManager.shared
        let showsMusic = (music.isPlaying || !music.isPlayerIdle) && BoringViewCoordinator.shared.musicLiveActivityEnabled
        let showsFace = !music.isPlaying && music.isPlayerIdle && Defaults[.showNotHumanFace]
        let padding = 2 * cornerRadiusInsets.closed.bottom
        let side = max(0, closed.height - 12)
        // Two gaps of 8 points, the default spacing, between what's on the sides and the middle.
        if showsMusic || SystemNotificationManager.shared.activeNotification != nil {
            return side + 8 + (closed.width - cornerRadiusInsets.closed.top) + 8 + side + padding
        }
        if showsFace {
            return side + 8 + (closed.width - 20) + 8 + 30 + padding
        }
        return closed.width - 20 + padding
    }

    /// Whether the notch is drawn on the screen at all.
    private func hasNotch(on screenUUID: String) -> Bool {
        Defaults[.displayMode] == .allDisplays || BoringViewCoordinator.shared.selectedScreenUUID == screenUUID
    }

    private func apply() {
        var new = [String: NotchAvoidance]()
        for (uuid, bar) in surroundings where hasNotch(on: uuid) {
            let wideWidth = wideWidth(on: uuid)
            let result = NotchAvoidance.resolve(bar, wideWidth: wideWidth)
            new[uuid] = result
            let covered = [NotchSide.left, .right].filter(result.coveredSides.contains).map { $0 == .left ? "left" : "right" }
            let decision = "wants \(wideWidth) points, gets \(result.isNarrow ? "narrow" : "wide"), covers: "
                + (covered.isEmpty ? "nothing" : covered.joined(separator: ", "))
                + ", notch \(bar.notch.minX)-\(bar.notch.maxX) of \(bar.center * 2)"
            if lastDecisions[uuid] != decision {
                lastDecisions[uuid] = decision
                logger.notice("The closed notch \(decision, privacy: .public)")
            }
        }
        avoidances = new
        let narrow = Set(new.filter(\.value.isNarrow).keys)
        if narrowScreens != narrow {
            narrowScreens = narrow
        }
        followPointer()
    }
}

private extension NSScreen {
    /// The display's bounds, with the origin at the top left of the main one.
    var displayBounds: CGRect {
        let number = deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
        return CGDisplayBounds(CGDirectDisplayID(number?.uint32Value ?? 0))
    }

    /// The span the hardware's notch covers, relative to the screen's left edge. A screen without
    /// a notch has none, and neither has one whose resolution keeps it below the notch.
    var notchSpan: NotchSurroundings.Span? {
        guard
            safeAreaInsets.top > 0,
            let left = auxiliaryTopLeftArea,
            let right = auxiliaryTopRightArea,
            right.minX > left.maxX
        else {
            return nil
        }
        return .init(minX: left.maxX - frame.minX, maxX: right.minX - frame.minX)
    }

    var menuBarHeight: CGFloat {
        max(safeAreaInsets.top, frame.maxY - visibleFrame.maxY)
    }
}

// MARK: - MenuBarAccessMenu

/// The items for the Accessibility permission in the app's own menu.
struct MenuBarAccessMenu: View {
    @ObservedObject private var controller = NotchAvoidanceController.shared

    var body: some View {
        if controller.isAuthorized {
            Button("Menu Bar Access Granted") {}
                .disabled(true)
        } else {
            Button("Grant Menu Bar Access…") {
                controller.requestAuthorization()
            }
        }
    }
}

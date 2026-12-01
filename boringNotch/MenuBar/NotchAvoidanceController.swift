//
//  NotchAvoidanceController.swift
//  boringNotch
//
//  Keeps the notch, which is drawn wider than it is for live activities, off the menu bar items
//  that macOS 27 folds away beside it, and off their « button. See `NotchAvoidance` for the rules.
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

    private var surroundings = [String: NotchSurroundings]()
    private var standIns = [String: OverflowStandInPanel]()

    /// The screens whose notch makes way for a click on the overflow button.
    private var screensMakingWay = Set<String>()
    private var pollTask: Task<Void, Never>?
    private var clickMonitor: Any?
    private var cancellables = Set<AnyCancellable>()

    /// While this lies in the future, the bar may be moving, and is looked at more often.
    private var busyUntil = Date.distantPast

    private init() { }

    func isNarrow(screenUUID: String?) -> Bool {
        screenUUID.map(narrowScreens.contains) ?? false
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
            BoringViewCoordinator.shared.objectWillChange.map { _ in () }.eraseToAnyPublisher(),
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
    }

    func stop() {
        pollTask?.cancel()
        pollTask = nil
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
            self.isAuthorized = isAuthorized
        }
        // Asked for once by itself. After that, there's an item in the app's menu for it.
        if !isAuthorized, !Defaults[.didRequestMenuBarAccess] {
            Defaults[.didRequestMenuBarAccess] = true
            XPCHelperClient.shared.requestAccessibilityAuthorization()
        }
        var new = [String: NotchSurroundings]()
        if isAuthorized {
            for screen in NSScreen.screens {
                guard
                    let uuid = screen.displayUUID,
                    let notch = screen.notchSpan,
                    let bar = await XPCHelperClient.shared.readMenuBar(on: screen.displayBounds)
                else {
                    continue
                }
                new[uuid] = NotchSurroundings(
                    center: screen.frame.width / 2,
                    notch: notch,
                    overflow: bar.overflow,
                    items: bar.items
                )
            }
        }
        guard !Task.isCancelled, new != surroundings else {
            return
        }
        surroundings = new
        apply()
    }

    // MARK: Applying

    /// How wide the closed notch would like to be: as wide as `ContentView` draws it for music
    /// and the face, or without either.
    private func wideWidth(on screenUUID: String) -> CGFloat {
        let closed = getClosedNotchSize(screenUUID: screenUUID)
        let music = MusicManager.shared
        let showsMusic = (music.isPlaying || !music.isPlayerIdle) && BoringViewCoordinator.shared.musicLiveActivityEnabled
        let showsFace = !music.isPlaying && music.isPlayerIdle && Defaults[.showNotHumanFace]
        let padding = 2 * cornerRadiusInsets.closed.bottom
        let side = max(0, closed.height - 12)
        // Two gaps of 8 points, the default spacing, between what's on the sides and the middle.
        if showsMusic {
            return side + 8 + (closed.width - cornerRadiusInsets.closed.top) + 8 + side + padding
        }
        if showsFace {
            return side + 8 + (closed.width - 20) + 8 + 30 + padding
        }
        return closed.width - 20 + padding
    }

    /// Whether the notch is drawn on the screen at all.
    private func hasNotch(on screenUUID: String) -> Bool {
        Defaults[.showOnAllDisplays] || BoringViewCoordinator.shared.selectedScreenUUID == screenUUID
    }

    private func apply() {
        var narrow = Set<String>()
        var wanted = [String: (frame: CGRect, isDrawn: Bool)]()
        for (uuid, bar) in surroundings where hasNotch(on: uuid) {
            guard let screen = NSScreen.screen(withUUID: uuid) else {
                continue
            }
            let wideWidth = wideWidth(on: uuid)
            let result = screensMakingWay.contains(uuid)
                ? .narrow
                : NotchAvoidance.resolve(bar, wideWidth: wideWidth)
            let decision = "wants \(wideWidth) points, gets \(result.isNarrow ? "narrow" : "wide"), stand-in: "
                + (result.standIn.map { "\($0.span.minX)-\($0.span.maxX)\($0.isDrawn ? " drawn" : "")" } ?? "none")
                + ", notch \(bar.notch.minX)-\(bar.notch.maxX) of \(bar.center * 2)"
            if lastDecisions[uuid] != decision {
                lastDecisions[uuid] = decision
                logger.notice("The closed notch \(decision, privacy: .public)")
            }
            if result.isNarrow {
                narrow.insert(uuid)
            }
            if let standIn = result.standIn {
                let frame = CGRect(
                    x: screen.frame.minX + standIn.span.minX,
                    y: screen.frame.maxY - screen.menuBarHeight,
                    width: standIn.span.maxX - standIn.span.minX,
                    height: screen.menuBarHeight
                )
                wanted[uuid] = (frame, standIn.isDrawn)
            }
        }
        if narrowScreens != narrow {
            narrowScreens = narrow
        }
        for (uuid, panel) in standIns where wanted[uuid] == nil {
            panel.close()
            standIns[uuid] = nil
        }
        for (uuid, standIn) in wanted {
            let panel = standIns[uuid] ?? OverflowStandInPanel { [weak self] in
                self?.clickOverflow(on: uuid)
            }
            standIns[uuid] = panel
            panel.show(at: standIn.frame, isDrawn: standIn.isDrawn)
        }
    }

    /// Clicks the system's overflow button, having the notch make way for that.
    private func clickOverflow(on screenUUID: String) {
        guard
            !screensMakingWay.contains(screenUUID),
            let screen = NSScreen.screen(withUUID: screenUUID),
            let overflow = surroundings[screenUUID]?.overflow
        else {
            return
        }
        screensMakingWay.insert(screenUUID)
        apply()
        Task {
            // Until the notch has been drawn narrow.
            try? await Task.sleep(for: .milliseconds(400))
            let x = (overflow.minX + overflow.maxX) / 2
            let isClicked = await XPCHelperClient.shared.clickMenuBarOverflow(atX: x, on: screen.displayBounds)
            logger.notice("Passed a click on to the overflow button at \(x, privacy: .public): \(isClicked, privacy: .public)")
            lookMoreOften()
            // From here on it stays narrow for as long as the items are shown.
            try? await Task.sleep(for: .milliseconds(700))
            screensMakingWay.remove(screenUUID)
            apply()
        }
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

// MARK: - OverflowStandInPanel

/// Takes clicks for the system's overflow button, next to the notch that covers it.
///
/// The button itself can't be moved: its position and size are read-only to Accessibility, and
/// setting them fails (measured on macOS 27.2).
private final class OverflowStandInPanel: NSPanel {
    private let button: NSButton
    private let onPress: () -> Void

    init(onPress: @escaping () -> Void) {
        self.onPress = onPress
        self.button = NSButton(title: "", target: nil, action: nil)
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        // A window that's entirely transparent lets clicks through.
        backgroundColor = .black.withAlphaComponent(0.01)
        hasShadow = false
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        level = .mainMenu + 3
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]
        animationBehavior = .none

        button.target = self
        button.action = #selector(press)
        button.isBordered = false
        button.contentTintColor = .labelColor
        button.toolTip = String(localized: "Show folded menu bar items")
        button.setAccessibilityLabel(button.toolTip)
        contentView = button
    }

    func show(at frame: CGRect, isDrawn: Bool) {
        button.image = isDrawn
            ? NSImage(systemSymbolName: "chevron.left.2", accessibilityDescription: nil)?
                .withSymbolConfiguration(.init(pointSize: 11, weight: .semibold))
            : nil
        button.imagePosition = isDrawn ? .imageOnly : .noImage
        if self.frame != frame {
            setFrame(frame, display: true)
        }
        if !isVisible {
            orderFrontRegardless()
        }
    }

    @objc private func press() {
        onPress()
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

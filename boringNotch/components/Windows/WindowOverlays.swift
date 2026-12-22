//
//  WindowOverlays.swift
//  boringNotch
//
//  Window previews outside the notch: over the Dock, beside Command-Tab, and the Option-Tab switcher.
//

import AppKit
import Combine
import Defaults
import KeyboardShortcuts
import SwiftUI

/// A borderless panel that appears without taking focus from the app in front.
@MainActor
private final class OverlayPanel: NSPanel {
    private var generation = 0

    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        level = .popUpMenu
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        animationBehavior = .none
        appearance = NSAppearance(named: .darkAqua)
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    /// Shows the content, sliding in from the given direction.
    func show(_ content: some View, slide: CGVector, place: (CGSize) -> CGPoint) {
        generation += 1
        let host = NSHostingView(rootView: AnyView(content))
        let size = host.fittingSize
        let frame = CGRect(origin: place(size), size: size)
        contentView = host
        guard !isVisible || alphaValue < 1 else {
            setFrame(frame, display: true)
            return
        }
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        alphaValue = 0
        setFrame(reduceMotion ? frame : frame.offsetBy(dx: slide.dx, dy: slide.dy), display: true)
        orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.22
            context.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.9, 0.3, 1)
            animator().alphaValue = 1
            animator().setFrame(frame, display: true)
        }
    }

    func hide() {
        guard isVisible else { return }
        generation += 1
        let current = generation
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.14
            animator().alphaValue = 0
        } completionHandler: {
            MainActor.assumeIsolated {
                // It may have been shown again in the meantime.
                guard self.generation == current else { return }
                self.orderOut(nil)
                self.contentView = nil
            }
        }
    }
}

private extension View {
    func overlayBackground() -> some View {
        background {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(.black.opacity(0.9))
                .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(.white.opacity(0.12)))
                .shadow(color: .black.opacity(0.4), radius: 14, y: 5)
        }
        .padding(20)
    }
}

/// Transparent margin around a panel's content that leaves room for its shadow.
private let overlayMargin: CGFloat = 20

/// The helper counts from the top of the main display, AppKit from its bottom.
private func flipped(_ rect: CGRect) -> CGRect {
    let height = NSScreen.screens.first?.frame.height ?? 0
    return CGRect(x: rect.minX, y: height - rect.maxY, width: rect.width, height: rect.height)
}

private func screen(containing point: CGPoint) -> NSScreen? {
    NSScreen.screens.first { NSMouseInRect(point, $0.frame, false) } ?? NSScreen.main
}

// MARK: - App previews

@MainActor
private final class AppPreviewModel: ObservableObject {
    @Published var windows: [AppWindow] = []
}

private struct AppPreviewView: View {
    @ObservedObject var model: AppPreviewModel
    let maxWidth: CGFloat
    let onAction: (AppWindow, WindowAction) -> Void

    private let card = CGSize(width: 184, height: 112)

    var body: some View {
        let width = CGFloat(model.windows.count) * (card.width + 12 + 4) - 4
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 4) {
                ForEach(model.windows) { window in
                    WindowCard(window: window, size: card, onAction: { onAction(window, $0) }) { onAction(window, .focus) }
                }
            }
        }
        .frame(width: max(0, min(width, maxWidth)), height: card.height + 33)
        .padding(8)
        .overlayBackground()
    }
}

/// Previews one app's windows beside its icon, in the Dock or in Command-Tab.
@MainActor
private final class AppPreviewController {
    private let panel = OverlayPanel()
    private let model = AppPreviewModel()
    private(set) var shownPath: String?
    private var anchor = CGRect.zero
    private var load: Task<Void, Never>?

    var isShown: Bool { shownPath != nil }

    /// The panel, its icon and the gap between them.
    func contains(_ point: CGPoint) -> Bool {
        guard isShown else { return false }
        let content = panel.frame.insetBy(dx: overlayMargin - 6, dy: overlayMargin - 6)
        if content.contains(point) || anchor.insetBy(dx: -4, dy: -4).contains(point) { return true }
        // Only the strip between icon and panel, so passing over a neighbouring icon still counts as leaving.
        return anchor.union(content).contains(point) && !anchorRow.contains(point)
    }

    private var anchorRow: CGRect {
        anchor.width > 0 && (panel.frame.minX > anchor.maxX || panel.frame.maxX < anchor.minX)
            ? CGRect(x: anchor.minX, y: -100_000, width: anchor.width, height: 200_000)
            : CGRect(x: -100_000, y: anchor.minY, width: 200_000, height: anchor.height)
    }

    func show(_ item: HelperAppIcon, app: NSRunningApplication, isInSwitcher: Bool, isStillWanted: @escaping () -> Bool) {
        let path = item.path ?? item.title
        load?.cancel()
        load = Task {
            let windows = await WindowManager.shared.list(for: [app])
            guard !Task.isCancelled, isStillWanted() else { return }
            guard !windows.isEmpty else { hide(); return }
            present(windows, path: path, anchor: flipped(item.frame), isInSwitcher: isInSwitcher)
            await WindowManager.shared.capture(windows)
        }
    }

    private func present(_ windows: [AppWindow], path: String, anchor: CGRect, isInSwitcher: Bool) {
        guard let screen = screen(containing: CGPoint(x: anchor.midX, y: anchor.midY)) else { return }
        model.windows = windows
        shownPath = path
        self.anchor = anchor

        // Which edge the Dock is on follows from where its icon is.
        let gaps = (left: anchor.midX - screen.frame.minX, right: screen.frame.maxX - anchor.midX, bottom: anchor.midY - screen.frame.minY)
        let isSide = !isInSwitcher && min(gaps.left, gaps.right) < gaps.bottom
        let isLeft = gaps.left < gaps.right
        let slide: CGVector = isSide ? CGVector(dx: isLeft ? -10 : 10, dy: 0) : CGVector(dx: 0, dy: isInSwitcher ? 10 : -10)
        let view = AppPreviewView(model: model, maxWidth: screen.frame.width - 120) { [weak self] in self?.act($1, on: $0) }

        panel.show(view, slide: slide) { size in
            var origin: CGPoint
            if isSide {
                origin = CGPoint(x: isLeft ? anchor.maxX + 6 - overlayMargin : anchor.minX - 6 + overlayMargin - size.width, y: anchor.midY - size.height / 2)
            } else if isInSwitcher {
                origin = CGPoint(x: anchor.midX - size.width / 2, y: anchor.minY - 10 + overlayMargin - size.height)
            } else {
                origin = CGPoint(x: anchor.midX - size.width / 2, y: anchor.maxY + 6 - overlayMargin)
            }
            origin.x = min(max(origin.x, screen.frame.minX), screen.frame.maxX - size.width)
            origin.y = min(max(origin.y, screen.frame.minY), screen.frame.maxY - size.height)
            return origin
        }
    }

    private func act(_ action: WindowAction, on window: AppWindow) {
        WindowManager.shared.perform(action, on: window)
        switch action {
        case .focus, .quit, .fullScreen: hide()
        case .close:
            model.windows.removeAll { $0.id == window.id }
            if model.windows.isEmpty { hide() }
        case .minimize, .restore:
            if let index = model.windows.firstIndex(where: { $0.id == window.id }) { model.windows[index].isMinimized = action == .minimize }
        }
    }

    func hide() {
        load?.cancel()
        shownPath = nil
        panel.hide()
    }
}

// MARK: - Switcher

@MainActor
private final class SwitcherModel: ObservableObject {
    @Published var windows: [AppWindow] = []
    @Published var selection = 0
}

private struct SwitcherView: View {
    @ObservedObject var model: SwitcherModel
    let columns: Int
    let maxHeight: CGFloat
    let onChoose: (Int) -> Void

    private let card = CGSize(width: 184, height: 112)

    var body: some View {
        let rows = (model.windows.count + columns - 1) / columns
        let height = CGFloat(rows) * (card.height + 33 + 6) - 6
        VStack(spacing: 8) {
            ScrollViewReader { scroller in
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVGrid(columns: Array(repeating: GridItem(.fixed(card.width + 12), spacing: 6), count: columns), spacing: 6) {
                        ForEach(Array(model.windows.enumerated()), id: \.element.id) { index, window in
                            WindowCard(window: window, size: card, isSelected: index == model.selection) { onChoose(index) }
                                .id(window.id)
                        }
                    }
                }
                .onChange(of: model.selection) {
                    guard model.windows.indices.contains(model.selection) else { return }
                    withAnimation(Motion.quick) { scroller.scrollTo(model.windows[model.selection].id) }
                }
            }
            .frame(width: CGFloat(columns) * (card.width + 18) - 6, height: min(height, maxHeight))
            if model.windows.indices.contains(model.selection) {
                Text(model.windows[model.selection].displayTitle)
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .frame(maxWidth: CGFloat(columns) * card.width)
            }
        }
        .padding(12)
        .overlayBackground()
    }
}

/// Hold the shortcut's modifier and press its key to step through windows; let go to switch.
@MainActor
private final class WindowSwitcher {
    private let panel = OverlayPanel()
    private let model = SwitcherModel()
    private var session: Task<Void, Never>?
    private var steps = 0

    private var isActive: Bool { session != nil }

    func step(_ direction: Int) {
        steps += direction
        guard !isActive else { select(steps); return }
        let held = (KeyboardShortcuts.getShortcut(for: .switchWindows)?.modifiers ?? .option).subtracting(.shift)
        // Escape only arrives together with the keys being held.
        KeyboardShortcuts.setShortcut(.init(.escape, modifiers: held), for: .cancelWindowSwitch)
        KeyboardShortcuts.enable(.cancelWindowSwitch)
        session = Task {
            let manager = WindowManager.shared
            let windows = await manager.list(for: WindowManager.regularApps())
            guard !Task.isCancelled else { return }
            guard !windows.isEmpty else { finish(); return }
            model.windows = windows
            select(steps)
            let pictures = Task { await manager.capture(windows) }
            defer { pictures.cancel() }

            // A quick tap switches straight away, without flashing the panel.
            var isShown = false
            let started = Date()
            while !Task.isCancelled, !held.isEmpty, NSEvent.modifierFlags.contains(held) {
                if !isShown, Date().timeIntervalSince(started) > 0.08 { present(); isShown = true }
                try? await Task.sleep(for: .milliseconds(16))
            }
            guard !Task.isCancelled else { return }
            choose(model.selection)
        }
    }

    private func select(_ index: Int) {
        guard !model.windows.isEmpty else { return }
        let count = model.windows.count
        model.selection = ((index % count) + count) % count
    }

    private func present() {
        guard let screen = screen(containing: NSEvent.mouseLocation) else { return }
        let fitting = max(1, Int((screen.visibleFrame.width - 140) / 202))
        let columns = min(model.windows.count, fitting, 6)
        let view = SwitcherView(model: model, columns: columns, maxHeight: screen.visibleFrame.height - 200) { [weak self] in self?.choose($0) }
        panel.show(view, slide: CGVector(dx: 0, dy: -10)) {
            CGPoint(x: screen.frame.midX - $0.width / 2, y: screen.visibleFrame.midY - $0.height / 2)
        }
    }

    private func choose(_ index: Int) {
        if model.windows.indices.contains(index) { WindowManager.shared.perform(.focus, on: model.windows[index]) }
        finish()
    }

    func finish() {
        KeyboardShortcuts.disable(.cancelWindowSwitch)
        session?.cancel()
        session = nil
        steps = 0
        panel.hide()
    }
}

// MARK: - Coordination

/// Starts and stops the overlays to match the settings, and stands aside while DockDoor is running.
@MainActor
final class WindowOverlays {
    static let shared = WindowOverlays()

    private let dockPreview = AppPreviewController()
    private let switcherPreview = AppPreviewController()
    private let switcher = WindowSwitcher()
    private var monitors: [Any] = []
    private var cancellables: Set<AnyCancellable> = []
    private var probe: Task<Void, Never>?
    private var lastProbe = Date.distantPast
    private var pending: (path: String, task: Task<Void, Never>)?
    private var watcher: Task<Void, Never>?
    private var commandTab: Task<Void, Never>?
    private var isStarted = false

    private init() {}

    func start() {
        guard !isStarted else { return }
        isStarted = true
        KeyboardShortcuts.onKeyDown(for: .switchWindows) { MainActor.assumeIsolated { WindowOverlays.shared.switcher.step(1) } }
        KeyboardShortcuts.onKeyDown(for: .switchWindowsBackwards) { MainActor.assumeIsolated { WindowOverlays.shared.switcher.step(-1) } }
        KeyboardShortcuts.onKeyDown(for: .cancelWindowSwitch) { MainActor.assumeIsolated { WindowOverlays.shared.switcher.finish() } }
        KeyboardShortcuts.disable(.cancelWindowSwitch)

        Defaults.publisher(keys: .dockPreviews, .windowSwitcher, .commandTabPreviews, .pauseForDockDoor)
            .map { _ in () }
            .merge(with: WindowManager.shared.$isDockDoorRunning.map { _ in () })
            .merge(with: NotificationCenter.default.publisher(for: .accessibilityAuthorizationChanged).map { _ in () })
            .receive(on: RunLoop.main)
            .sink { _ in MainActor.assumeIsolated { WindowOverlays.shared.apply() } }
            .store(in: &cancellables)
        apply()
    }

    private func apply() {
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
        let isPaused = WindowManager.shared.isDockDoorRunning && Defaults[.pauseForDockDoor]
        if Defaults[.windowSwitcher] && !isPaused {
            KeyboardShortcuts.enable(.switchWindows, .switchWindowsBackwards)
        } else {
            KeyboardShortcuts.disable(.switchWindows, .switchWindowsBackwards)
        }
        if Defaults[.dockPreviews] && !isPaused {
            watch(.mouseMoved) { $0.pointerMoved() }
            watch([.leftMouseDown, .rightMouseDown]) { overlays in
                overlays.pending?.task.cancel()
                overlays.pending = nil
                overlays.dockPreview.hide()
            }
        } else {
            dockPreview.hide()
        }
        if Defaults[.commandTabPreviews] && !isPaused {
            watch(.flagsChanged) { $0.modifiersChanged() }
        } else {
            switcherPreview.hide()
        }
    }

    private func watch(_ events: NSEvent.EventTypeMask, _ action: @escaping @MainActor (WindowOverlays) -> Void) {
        if let monitor = NSEvent.addGlobalMonitorForEvents(matching: events, handler: { _ in
            MainActor.assumeIsolated { action(WindowOverlays.shared) }
        }) { monitors.append(monitor) }
    }

    // MARK: Dock

    private func pointerMoved() {
        let point = NSEvent.mouseLocation
        guard isNearDockEdge(point) else {
            pending?.task.cancel()
            pending = nil
            return
        }
        guard probe == nil, Date().timeIntervalSince(lastProbe) > 0.05, !dockPreview.contains(point) else { return }
        lastProbe = Date()
        probe = Task {
            let item = await Self.dockItemUnderPointer()
            probe = nil
            hovered(item)
        }
    }

    private static func dockItemUnderPointer() async -> HelperAppIcon? {
        let point = NSEvent.mouseLocation
        let height = NSScreen.screens.first?.frame.height ?? 0
        return await XPCHelperClient.shared.dockItem(at: CGPoint(x: point.x, y: height - point.y))
    }

    private func isNearDockEdge(_ point: CGPoint) -> Bool {
        guard let frame = screen(containing: point)?.frame else { return false }
        return point.y - frame.minY < 150 || point.x - frame.minX < 150 || frame.maxX - point.x < 150
    }

    private func hovered(_ item: HelperAppIcon?) {
        guard let item, let path = item.path, let app = Self.runningApp(path: path) else {
            pending?.task.cancel()
            pending = nil
            return
        }
        guard path != dockPreview.shownPath, path != pending?.path else { return }
        pending?.task.cancel()
        // Moving along the Dock with a preview open switches at once.
        let delay = dockPreview.isShown ? 0.05 : Defaults[.dockPreviewDelay]
        pending = (path, Task {
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled else { return }
            // A Dock that hides itself was still sliding in before, so ask again where the icon is.
            let current = await Self.dockItemUnderPointer()
            guard !Task.isCancelled else { return }
            pending = nil
            guard let item = current, item.path == path else { return }
            let icon = flipped(item.frame)
            dockPreview.show(item, app: app, isInSwitcher: false) { icon.insetBy(dx: -6, dy: -6).contains(NSEvent.mouseLocation) }
            hideWhenPointerLeaves()
        })
    }

    private func hideWhenPointerLeaves() {
        guard watcher == nil else { return }
        watcher = Task {
            // Loading takes a moment before there is anything to leave.
            try? await Task.sleep(for: .milliseconds(600))
            var outside = 0
            while dockPreview.isShown, outside < 4 {
                outside = dockPreview.contains(NSEvent.mouseLocation) ? 0 : outside + 1
                try? await Task.sleep(for: .milliseconds(70))
            }
            dockPreview.hide()
            watcher = nil
        }
    }

    private static func runningApp(path: String) -> NSRunningApplication? {
        let wanted = URL(fileURLWithPath: path).standardizedFileURL.path
        return WindowManager.regularApps().first { $0.bundleURL?.standardizedFileURL.path == wanted }
    }

    // MARK: Command-Tab

    private func modifiersChanged() {
        guard NSEvent.modifierFlags.contains(.command), commandTab == nil else { return }
        commandTab = Task {
            defer { commandTab = nil }
            // Most uses of Command are other shortcuts, over before this.
            try? await Task.sleep(for: .milliseconds(160))
            while NSEvent.modifierFlags.contains(.command) {
                if let item = await XPCHelperClient.shared.appSwitcherSelection() {
                    if (item.path ?? item.title) != switcherPreview.shownPath {
                        let app = item.path.flatMap(Self.runningApp) ?? WindowManager.regularApps().first { $0.localizedName == item.title }
                        if let app {
                            switcherPreview.show(item, app: app, isInSwitcher: true) { NSEvent.modifierFlags.contains(.command) }
                        } else {
                            switcherPreview.hide()
                        }
                    }
                } else if switcherPreview.isShown {
                    switcherPreview.hide()
                }
                try? await Task.sleep(for: .milliseconds(90))
            }
            switcherPreview.hide()
        }
    }
}

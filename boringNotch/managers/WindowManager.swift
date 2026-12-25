//
//  WindowManager.swift
//  boringNotch
//
//  Open windows of every app: their list, pictures and controls.
//

import AppKit
import Defaults
import ScreenCaptureKit

struct AppWindow: Identifiable, Equatable {
    let id: CGWindowID
    let pid: pid_t
    let appName: String
    let title: String
    let size: CGSize
    var isMinimized: Bool
    var isFullScreen: Bool

    var displayTitle: String { title.isEmpty ? appName : title }
}

enum WindowAction: String {
    case focus, close, minimize, restore, fullScreen, quit
}

@MainActor
final class WindowManager: ObservableObject {
    static let shared = WindowManager()
    static let dockDoorID = "com.ethanbills.DockDoor"

    @Published private(set) var windows: [AppWindow] = []
    @Published private(set) var hasLoaded = false
    @Published private(set) var thumbnails: [CGWindowID: NSImage] = [:]
    @Published private(set) var canCaptureScreen = CGPreflightScreenCaptureAccess()
    @Published private(set) var isDockDoorRunning = false

    private let client = XPCHelperClient.shared
    private var recentApps: [pid_t] = []
    private var icons: [pid_t: NSImage] = [:]
    private var observers: [Any] = []

    private init() {
        let center = NSWorkspace.shared.notificationCenter
        observers.append(center.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { note in
            guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
            let pid = app.processIdentifier
            MainActor.assumeIsolated { WindowManager.shared.noteActivated(pid) }
        })
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { WindowManager.shared.checkDockDoor() }
            })
        }
        isDockDoorRunning = !NSRunningApplication.runningApplications(withBundleIdentifier: Self.dockDoorID).isEmpty
        if let front = NSWorkspace.shared.frontmostApplication { recentApps = [front.processIdentifier] }
    }

    private func noteActivated(_ pid: pid_t) {
        recentApps.removeAll { $0 == pid }
        recentApps.insert(pid, at: 0)
    }

    private func checkDockDoor() {
        let isRunning = !NSRunningApplication.runningApplications(withBundleIdentifier: Self.dockDoorID).isEmpty
        if isRunning != isDockDoorRunning { isDockDoorRunning = isRunning }
        icons = icons.filter { NSRunningApplication(processIdentifier: $0.key) != nil }
    }

    // MARK: - Listing

    /// Reloads the full list, most recently used first.
    func refresh() async {
        let found = await list(for: Self.regularApps())
        if found != windows { windows = found }
        hasLoaded = true
        let ids = Set(found.map(\.id))
        thumbnails = thumbnails.filter { ids.contains($0.key) }
        await capture(found)
    }

    func list(for apps: [NSRunningApplication]) async -> [AppWindow] {
        let names = Dictionary(apps.map { ($0.processIdentifier, $0.localizedName ?? "") }, uniquingKeysWith: { first, _ in first })
        guard let reported = await client.appWindows(pids: Array(names.keys)) else { return [] }
        let stacking = Self.onScreenOrder()
        let recency = Dictionary(recentApps.enumerated().map { ($1, $0) }, uniquingKeysWith: min)
        func rank(_ window: HelperWindow) -> (Int, Int, Int) {
            (window.isMinimized ? 2 : stacking[window.id] == nil ? 1 : 0, stacking[window.id] ?? recency[window.pid] ?? .max, Int(window.id))
        }
        return reported.sorted { rank($0) < rank($1) }.map {
            AppWindow(id: $0.id, pid: $0.pid, appName: names[$0.pid] ?? "", title: $0.title, size: $0.frame.size,
                      isMinimized: $0.isMinimized, isFullScreen: $0.isFullScreen)
        }
    }

    static func regularApps() -> [NSRunningApplication] {
        NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular && !$0.isTerminated }
    }

    /// Front to back. This needs no permission as it leaves out titles and pictures.
    private static func onScreenOrder() -> [CGWindowID: Int] {
        let info = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        let ids = info.compactMap { ($0[kCGWindowNumber as String] as? NSNumber)?.uint32Value }
        return Dictionary(ids.enumerated().map { ($1, $0) }, uniquingKeysWith: min)
    }

    func icon(for pid: pid_t) -> NSImage? {
        if let icon = icons[pid] { return icon }
        let icon = NSRunningApplication(processIdentifier: pid)?.icon
        icons[pid] = icon
        return icon
    }

    // MARK: - Pictures

    func requestScreenCapture() {
        canCaptureScreen = CGRequestScreenCaptureAccess()
        if !canCaptureScreen, let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            NSWorkspace.shared.open(url)
        }
    }

    func checkScreenCapture() {
        let allowed = CGPreflightScreenCaptureAccess()
        if allowed != canCaptureScreen { canCaptureScreen = allowed }
    }

    func capture(_ wanted: [AppWindow]) async {
        checkScreenCapture()
        // Without permission this call would make macOS ask, at a moment nobody chose.
        guard canCaptureScreen, !wanted.isEmpty,
              let content = try? await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: false) else { return }
        let available = Dictionary(content.windows.map { ($0.windowID, $0) }, uniquingKeysWith: { first, _ in first })
        await withTaskGroup(of: (CGWindowID, CGImage?).self) { group in
            for window in wanted {
                // A minimized window has no current picture; keep the last one.
                if window.isMinimized && thumbnails[window.id] != nil { continue }
                guard let source = available[window.id] else { continue }
                group.addTask { (window.id, await Self.picture(of: source)) }
            }
            for await (id, image) in group {
                guard let image else { continue }
                thumbnails[id] = NSImage(cgImage: image, size: NSSize(width: image.width / 2, height: image.height / 2))
            }
        }
    }

    private nonisolated static func picture(of window: SCWindow) async -> CGImage? {
        guard window.frame.width > 0, window.frame.height > 0 else { return nil }
        let configuration = SCStreamConfiguration()
        let scale = min(2, 480 / window.frame.width, 320 / window.frame.height)
        configuration.width = max(1, Int(window.frame.width * scale))
        configuration.height = max(1, Int(window.frame.height * scale))
        configuration.showsCursor = false
        configuration.ignoreShadowsSingleWindow = true
        return try? await SCScreenshotManager.captureImage(
            contentFilter: SCContentFilter(desktopIndependentWindow: window), configuration: configuration)
    }

    // MARK: - Controls

    func perform(_ action: WindowAction, on window: AppWindow) {
        switch action {
        case .close: windows.removeAll { $0.id == window.id }
        case .quit: windows.removeAll { $0.pid == window.pid }
        case .minimize, .restore:
            if let index = windows.firstIndex(where: { $0.id == window.id }) { windows[index].isMinimized = action == .minimize }
        case .focus, .fullScreen: break
        }
        Task {
            let succeeded = await client.performWindowAction(action.rawValue, windowID: window.id, pid: window.pid)
            if !succeeded, action == .focus { NSRunningApplication(processIdentifier: window.pid)?.activate() }
            guard action != .focus else { return }
            // The app may refuse, or ask about unsaved changes first.
            try? await Task.sleep(for: .milliseconds(700))
            await refresh()
        }
    }
}

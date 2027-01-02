//
//  WindowAccess.swift
//  Lists and controls other apps' windows, and finds the icon under the pointer in the Dock.
//
//  Runs in the non-sandboxed XPC helper: macOS keeps Accessibility from controlling apps inside the sandbox.
//

import AppKit
import ApplicationServices

@_silgen_name("_AXUIElementGetWindow")
private func _AXUIElementGetWindow(_ element: AXUIElement, _ id: UnsafeMutablePointer<CGWindowID>) -> AXError
@_silgen_name("_AXUIElementCreateWithRemoteToken")
private func _AXUIElementCreateWithRemoteToken(_ data: CFData) -> Unmanaged<AXUIElement>?

enum WindowAccess {
    // MARK: - Listing

    static func windows(of pids: [pid_t]) -> [HelperWindow] {
        guard !pids.isEmpty else { return [] }
        var results = [[HelperWindow]](repeating: [], count: pids.count)
        let lock = NSLock()
        // Apps answer separately, so one slow app doesn't hold up the others.
        DispatchQueue.concurrentPerform(iterations: pids.count) { index in
            let found = elements(of: pids[index]).compactMap { describe($0.value, id: $0.key, pid: pids[index]) }
            lock.withLock { results[index] = found }
        }
        return results.flatMap { $0 }
    }

    private static func describe(_ window: AXUIElement, id: CGWindowID, pid: pid_t) -> HelperWindow? {
        let subrole: String? = window.value(kAXSubroleAttribute)
        guard subrole == kAXStandardWindowSubrole || subrole == kAXDialogSubrole else { return nil }
        let frame = window.frame ?? .zero
        let isMinimized = window.value(kAXMinimizedAttribute) ?? false
        guard isMinimized || (frame.width >= 100 && frame.height >= 60) else { return nil }
        return HelperWindow(
            id: id, pid: pid, title: window.value(kAXTitleAttribute) ?? "", frame: frame,
            isMinimized: isMinimized, isFullScreen: window.value("AXFullScreen") ?? false)
    }

    private static func elements(of pid: pid_t) -> [CGWindowID: AXUIElement] {
        var found: [CGWindowID: AXUIElement] = [:]
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.3)
        let listed: [AXUIElement] = app.value(kAXWindowsAttribute) ?? []
        for window in listed {
            if let id = window.windowID { found[id] = window }
        }

        // The list leaves out windows on other Spaces. They can still be reached by their element number.
        var token = Data(count: 20)
        token.replaceSubrange(0..<4, with: withUnsafeBytes(of: pid) { Data($0) })
        token.replaceSubrange(8..<12, with: withUnsafeBytes(of: Int32(0x636F_636F)) { Data($0) })
        let deadline = Date().addingTimeInterval(0.08)
        for number in UInt64(0)..<1000 {
            token.replaceSubrange(12..<20, with: withUnsafeBytes(of: number) { Data($0) })
            if let element = _AXUIElementCreateWithRemoteToken(token as CFData)?.takeRetainedValue(),
               let id = element.windowID, found[id] == nil, element.value(kAXRoleAttribute) == kAXWindowRole,
               // Apps also keep hidden windows for their own use; those have no title.
               let title: String = element.value(kAXTitleAttribute), !title.isEmpty {
                found[id] = element
            }
            if Date() > deadline { break }
        }
        return found
    }

    // MARK: - Actions

    static func perform(_ action: String, windowID: CGWindowID, pid: pid_t) -> Bool {
        // These two concern the app, so they work without finding a window.
        switch action {
        case "quit": return NSRunningApplication(processIdentifier: pid)?.terminate() ?? false
        case "activate": return bringForward(pid, windowID: 0)
        default: break
        }
        guard let window = elements(of: pid)[windowID] else { return false }
        switch action {
        case "focus":
            window.set(kAXMinimizedAttribute, false)
            let didActivate = bringForward(pid, windowID: windowID)
            window.set(kAXMainAttribute, true)
            return AXUIElementPerformAction(window, kAXRaiseAction as CFString) == .success || didActivate
        case "close":
            guard let button: AXUIElement = window.element(kAXCloseButtonAttribute) else { return false }
            return AXUIElementPerformAction(button, kAXPressAction as CFString) == .success
        case "minimize":
            return window.set(kAXMinimizedAttribute, true)
        case "restore":
            return window.set(kAXMinimizedAttribute, false)
        case "fullScreen":
            return window.set("AXFullScreen", !(window.value("AXFullScreen") ?? false))
        default:
            return false
        }
    }

    private typealias GetProcess = @convention(c) (pid_t, UnsafeMutablePointer<ProcessSerialNumber>) -> OSStatus
    private typealias SetFrontProcess = @convention(c) (UnsafeMutablePointer<ProcessSerialNumber>, CGWindowID, UInt32) -> CGError
    private static let getProcess = symbol(
        "GetProcessForPID", in: "/System/Library/Frameworks/ApplicationServices.framework/ApplicationServices", as: GetProcess.self)
    private static let setFrontProcess = symbol(
        "_SLPSSetFrontProcessWithOptions", in: "/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", as: SetFrontProcess.self)

    private static func symbol<T>(_ name: String, in library: String, as type: T.Type) -> T? {
        guard let handle = dlopen(library, RTLD_LAZY), let address = dlsym(handle, name) else { return nil }
        return unsafeBitCast(address, to: type)
    }

    /// A background process can't normally activate another app, so ask the window server first.
    private static func bringForward(_ pid: pid_t, windowID: CGWindowID) -> Bool {
        var process = ProcessSerialNumber()
        if let getProcess, let setFrontProcess, getProcess(pid, &process) == noErr {
            let userGenerated: UInt32 = 0x200
            if setFrontProcess(&process, windowID, userGenerated) == .success { return true }
        }
        return AXUIElementCreateApplication(pid).set(kAXFrontmostAttribute, true)
    }

    // MARK: - Dock

    private static var dock: AXUIElement? {
        guard AXIsProcessTrusted(),
              let app = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first else { return nil }
        let element = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(element, 0.3)
        return element
    }

    static func dockItem(at point: CGPoint) -> HelperAppIcon? {
        guard let dock else { return nil }
        var hit: AXUIElement?
        guard AXUIElementCopyElementAtPosition(dock, Float(point.x), Float(point.y), &hit) == .success, let hit,
              hit.value(kAXSubroleAttribute) == "AXApplicationDockItem" else { return nil }
        return icon(hit)
    }

    static func appSwitcherSelection() -> HelperAppIcon? {
        let children: [AXUIElement] = dock?.value(kAXChildrenAttribute) ?? []
        guard let switcher = children.first(where: { $0.value(kAXSubroleAttribute) == "AXProcessSwitcherList" }) else { return nil }
        let selected: [AXUIElement] = switcher.value(kAXSelectedChildrenAttribute) ?? []
        guard let item = selected.first, let found = icon(item) else { return nil }
        // Previews go beside the whole switcher, centred on the chosen icon.
        var frame = found.frame
        if let whole = switcher.frame {
            frame.origin.y = whole.minY
            frame.size.height = whole.height
        }
        return HelperAppIcon(title: found.title, path: found.path, frame: frame)
    }

    private static func icon(_ element: AXUIElement) -> HelperAppIcon? {
        guard let frame = element.frame else { return nil }
        let url: URL? = element.value(kAXURLAttribute)
        return HelperAppIcon(title: element.value(kAXTitleAttribute) ?? "", path: url?.path, frame: frame)
    }
}

private extension AXUIElement {
    func copy(_ attribute: String) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(self, attribute as CFString, &value) == .success ? value : nil
    }

    func value<T>(_ attribute: String) -> T? { copy(attribute) as? T }

    func element(_ attribute: String) -> AXUIElement? {
        guard let value = copy(attribute), CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return unsafeDowncast(value, to: AXUIElement.self)
    }

    @discardableResult
    func set(_ attribute: String, _ value: Bool) -> Bool {
        AXUIElementSetAttributeValue(self, attribute as CFString, value as CFBoolean) == .success
    }

    var windowID: CGWindowID? {
        var id = CGWindowID(0)
        return _AXUIElementGetWindow(self, &id) == .success && id != 0 ? id : nil
    }

    var frame: CGRect? {
        guard let position = copy(kAXPositionAttribute), CFGetTypeID(position) == AXValueGetTypeID(),
              let size = copy(kAXSizeAttribute), CFGetTypeID(size) == AXValueGetTypeID() else { return nil }
        var frame = CGRect.zero
        guard AXValueGetValue(unsafeDowncast(position, to: AXValue.self), .cgPoint, &frame.origin),
              AXValueGetValue(unsafeDowncast(size, to: AXValue.self), .cgSize, &frame.size) else { return nil }
        return frame
    }
}

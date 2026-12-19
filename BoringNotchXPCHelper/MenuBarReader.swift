//
//  MenuBarReader.swift
//  BoringNotchXPCHelper
//
//  How to find the overflow control was learned from Ice's support for macOS 27, by
//  RabenkoYevhenii and contributors (https://github.com/jordanbaird/Ice/pull/995, GPLv3).
//

import AppKit
import ApplicationServices

/// Reads what macOS 27 draws in a display's menu bar.
///
/// MenuBarAgent has a window for each display's bar that lists what is drawn there, also while
/// another display's bar is the active one. So unlike the items themselves, which take asking
/// every application, this takes asking a single process.
enum MenuBarReader {
    struct Bar {
        var overflow: CGRect?
        var items = [CGRect]()
    }

    /// Reading takes about 50 ms, and must not hold up the service's other work.
    static let queue = DispatchQueue(label: "theboringteam.boringnotch.MenuBarReader", qos: .userInitiated)

    /// The identifiers of the control for folded items, for either of its states.
    private static let overflowIdentifiers: Set = ["menu-bar-overflow-indicator", "menu-bar-overflow-indicator-expanded"]

    static func read(_ display: CGRect) -> Bar? {
        guard
            AXIsProcessTrusted(),
            let agent = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.MenuBarAgent").first
        else {
            return nil
        }
        let application = AXUIElementCreateApplication(agent.processIdentifier)
        AXUIElementSetMessagingTimeout(application, 0.5)
        let windows = (attribute(application, kAXWindowsAttribute) as? [AXUIElement] ?? []).filter { window in
            frame(of: window).map { display.contains(CGPoint(x: $0.midX, y: $0.minY + 1)) } ?? false
        }
        guard !windows.isEmpty else {
            return nil
        }
        var bar = Bar()
        for child in windows.flatMap({ attribute($0, kAXChildrenAttribute) as? [AXUIElement] ?? [] }) {
            let isOverflow = (attribute(child, kAXIdentifierAttribute) as? String).map(overflowIdentifiers.contains) ?? false
            // The drawn frame of an item belongs to the element inside the one listed.
            let inner = (attribute(child, kAXChildrenAttribute) as? [AXUIElement])?.first ?? child
            guard
                let childFrame = frame(of: isOverflow ? child : inner),
                childFrame.width > 1, childFrame.width < display.width / 2,
                // Items with no geometry on this display are reported at the origin.
                childFrame.minX > display.minX + 1, childFrame.maxX <= display.maxX,
                childFrame.minY >= display.minY, childFrame.minY < display.minY + 60
            else {
                continue
            }
            if isOverflow {
                bar.overflow = childFrame
            } else {
                bar.items.append(childFrame)
            }
        }
        bar.items.sort { $0.minX < $1.minX }
        return bar
    }

    /// The frames of an application's menus, as far as they are in the display's bar.
    static func readMenus(of processIdentifier: pid_t, on display: CGRect) -> [CGRect] {
        guard AXIsProcessTrusted(), processIdentifier > 0 else {
            return []
        }
        // Unlike MenuBarAgent, an application may well be busy.
        func impatient(_ element: AXUIElement) -> AXUIElement {
            AXUIElementSetMessagingTimeout(element, 0.1)
            return element
        }
        let application = impatient(AXUIElementCreateApplication(processIdentifier))
        guard
            let value = attribute(application, kAXMenuBarAttribute), CFGetTypeID(value) == AXUIElementGetTypeID(),
            let menus = attribute(impatient(value as! AXUIElement), kAXChildrenAttribute) as? [AXUIElement]
        else {
            return []
        }
        var frames = [CGRect]()
        for menu in menus {
            guard let frame = frame(of: impatient(menu)) else {
                break
            }
            if frame.width > 1, display.contains(CGPoint(x: frame.midX, y: frame.minY + 1)), frame.minY < display.minY + 60 {
                frames.append(frame)
            }
        }
        return frames
    }

    private static func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
    }

    private static func frame(of element: AXUIElement) -> CGRect? {
        guard
            let position = attribute(element, kAXPositionAttribute), CFGetTypeID(position) == AXValueGetTypeID(),
            let size = attribute(element, kAXSizeAttribute), CFGetTypeID(size) == AXValueGetTypeID()
        else {
            return nil
        }
        var origin = CGPoint.zero
        var extent = CGSize.zero
        guard
            AXValueGetValue(position as! AXValue, .cgPoint, &origin),
            AXValueGetValue(size as! AXValue, .cgSize, &extent)
        else {
            return nil
        }
        return CGRect(origin: origin, size: extent)
    }
}

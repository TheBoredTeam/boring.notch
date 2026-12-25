//
//  BoringNotchXPCHelperProtocol.swift
//  BoringNotchXPCHelper
//
//  Created by Alexander on 2025-11-16.
//

import Foundation

enum BoringNotchAppBundleNames {
    static let legacy = "boringNotch.app"
    static let current = "Boring Notch.app"
}

@objc protocol BoringNotchXPCHelperLunarListener {
    func lunarEventDidUpdate(_ event: BNLunarBrightnessEvent)
    func lunarStreamDidStop(_ reason: String?)
}

@objc(BNLunarBrightnessEvent)
final class BNLunarBrightnessEvent: NSObject, NSSecureCoding {
    static var supportsSecureCoding: Bool { true }

    let brightness: Double
    let display: Int

    init(brightness: Double, display: Int) {
        self.brightness = brightness
        self.display = display
        super.init()
    }

    required init?(coder: NSCoder) {
        brightness = coder.decodeDouble(forKey: "brightness")
        display = coder.decodeInteger(forKey: "display")
        super.init()
    }

    func encode(with coder: NSCoder) {
        coder.encode(brightness, forKey: "brightness")
        coder.encode(display, forKey: "display")
    }
}

@objc protocol BoringNotchXPCHelperProtocol {
    func isAccessibilityAuthorized(with reply: @escaping (Bool) -> Void)
    func migrateLegacyAppBundle(from sourcePath: String, to destinationPath: String, with reply: @escaping (Bool) -> Void)
    func requestAccessibilityAuthorization()
    func ensureAccessibilityAuthorization(_ promptIfNeeded: Bool, with reply: @escaping (Bool) -> Void)
    func currentKeyboardBrightness(with reply: @escaping (NSNumber?) -> Void)
    func setKeyboardBrightness(_ value: Float, with reply: @escaping (Bool) -> Void)
    func displayIDForBrightness(with reply: @escaping (NSNumber?) -> Void)
    func currentScreenBrightness(with reply: @escaping (NSNumber?) -> Void)
    func setScreenBrightness(_ value: Float, with reply: @escaping (Bool) -> Void)
    func adjustScreenBrightness(by value: Float, with reply: @escaping (NSNumber?) -> Void)
    func isLunarAvailable(with reply: @escaping (Bool) -> Void)
    func startLunarEventStream(with reply: @escaping (Bool) -> Void)
    func stopLunarEventStream()
    func setLunarOSDHidden(_ hide: Bool, with reply: @escaping (Bool) -> Void)
    func startNotificationWatching(with reply: @escaping (Bool) -> Void)
    func stopNotificationWatching()
    func setNotificationFilter(_ bundleIDs: [String], allApps: Bool)
    // External display brightness over DDC/CI.
    func externalDisplayBrightness(_ displayID: UInt32, with reply: @escaping (NSNumber?) -> Void)
    func setExternalDisplayBrightness(_ value: Float, displayID: UInt32, with reply: @escaping (Bool) -> Void)
    // Windows of other apps, through Accessibility. Replies are JSON.
    func appWindows(_ pids: [NSNumber], with reply: @escaping (Data?) -> Void)
    func performWindowAction(_ action: String, windowID: UInt32, pid: Int32, with reply: @escaping (Bool) -> Void)
    func dockItem(atX x: Double, y: Double, with reply: @escaping (Data?) -> Void)
    func appSwitcherSelection(with reply: @escaping (Data?) -> Void)
    // Playlists saved on this Mac by the Spotify app. The reply is JSON.
    func spotifyPlaylists(with reply: @escaping (Data?) -> Void)
}

/// A window as the helper reports it. Coordinates start at the top left of the main display.
struct HelperWindow: Codable {
    let id: UInt32
    let pid: Int32
    let title: String
    let frame: CGRect
    let isMinimized: Bool
    let isFullScreen: Bool
}

/// An icon in the Dock or in the Command-Tab switcher.
struct HelperAppIcon: Codable {
    let title: String
    let path: String?
    let frame: CGRect
}

/// A playlist as the Spotify app stores it. The name is missing until Spotify has loaded the playlist once.
struct HelperPlaylist: Codable {
    let uri: String
    let name: String?
    let count: Int?
    let isEpisodes: Bool
    let imageURL: URL?
}

@objc protocol BoringNotchXPCHelperDelegate {
    func notificationDidAppear(_ payload: [String: String])
}

@objc protocol BoringNotchXPCAppDelegate: BoringNotchXPCHelperLunarListener, BoringNotchXPCHelperDelegate {}

import Foundation

extension NotchActivityID {
    public static let power: NotchActivityID = "power"
    public static let hud: NotchActivityID = "hud"
    public static let adhan: NotchActivityID = "adhan"
    public static let music: NotchActivityID = "music"
    public static let songTitle: NotchActivityID = "song-title"
    public static let face: NotchActivityID = "face"
    public static let dhikr: NotchActivityID = "dhikr"
}

extension NotchRequest {
    public static func power() -> NotchRequest {
        NotchRequest(id: .power, priority: .system, places: [.wings], lifetime: .seconds(3), whenBlocked: .skip)
    }

    public static func hud(inline: Bool, showsInOpenNotch: Bool, for duration: TimeInterval) -> NotchRequest {
        var places: Set<NotchPlace> = [inline ? .wings : .row]
        if showsInOpenNotch {
            places.insert(.header)
        }
        return NotchRequest(
            id: .hud, priority: .hud, places: places, lifetime: .seconds(duration), whenBlocked: .skip,
            blocksHoverOpen: true
        )
    }

    public static func prayerAlert(isAdhan: Bool) -> NotchRequest {
        NotchRequest(
            id: .adhan, priority: .adhan, places: [.wings, .header],
            lifetime: isAdhan ? .untilWithdrawn : .seconds(PrayerAlertQueue.noticeDuration),
            blocksHoverOpen: true
        )
    }

    public static func music(isPlaying: Bool) -> NotchRequest {
        NotchRequest(
            id: .music, priority: .nowPlaying, places: [.wings], isActive: isPlaying, visibility: .unlessNotchHidden
        )
    }

    public static func songTitle(for duration: TimeInterval) -> NotchRequest {
        NotchRequest(
            id: .songTitle, priority: .nowPlaying, places: [.row], lifetime: .seconds(duration), whenBlocked: .skip,
            visibility: .unlessNotchHidden, blocksHoverOpen: true
        )
    }

    public static func face() -> NotchRequest {
        NotchRequest(id: .face, priority: .companion, places: [.wings], visibility: .unlessNotchHidden)
    }

    public static func dhikr() -> NotchRequest {
        NotchRequest(
            id: .dhikr, priority: .reminder, places: [.row], lifetime: .seconds(8), whenBlocked: .skip,
            visibility: .neverInFullScreen
        )
    }
}

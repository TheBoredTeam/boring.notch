import Foundation

public struct NotchActivityID: RawRepresentable, Hashable, Sendable, ExpressibleByStringLiteral {
    public let rawValue: String

    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    public init(stringLiteral value: String) {
        rawValue = value
    }
}

public enum NotchPriority: Int, Comparable, CaseIterable, Sendable {
    case reminder, companion, status, timer, nowPlaying, notice, timely, adhan, hud, system

    public static func < (lhs: Self, rhs: Self) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}

public enum NotchPlace: Sendable {
    case wings, row, header
}

public struct NotchRequest: Equatable, Sendable {
    public enum Lifetime: Equatable, Sendable {
        case untilWithdrawn
        case seconds(TimeInterval)
    }

    public enum WhenBlocked: Equatable, Sendable {
        case wait(until: Date?)
        case skip
    }

    public enum Visibility: Sendable {
        case always, unlessNotchHidden, neverInFullScreen
    }

    public let id: NotchActivityID
    public var priority: NotchPriority
    public var places: Set<NotchPlace>
    public var isActive: Bool
    public var lifetime: Lifetime
    public var whenBlocked: WhenBlocked
    public var visibility: Visibility
    public var blocksHoverOpen: Bool

    public init(
        id: NotchActivityID,
        priority: NotchPriority,
        places: Set<NotchPlace>,
        isActive: Bool = true,
        lifetime: Lifetime = .untilWithdrawn,
        whenBlocked: WhenBlocked = .wait(until: nil),
        visibility: Visibility = .always,
        blocksHoverOpen: Bool = false
    ) {
        self.id = id
        self.priority = priority
        self.places = places
        self.isActive = isActive
        self.lifetime = lifetime
        self.whenBlocked = whenBlocked
        self.visibility = visibility
        self.blocksHoverOpen = blocksHoverOpen
    }
}

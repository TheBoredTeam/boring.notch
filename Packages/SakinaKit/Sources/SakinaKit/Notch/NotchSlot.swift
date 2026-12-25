import Foundation

public struct NotchScreen: Hashable, Sendable {
    public let id: String
    public var isOpen: Bool
    public var isNotchHidden: Bool
    public var isFullScreen: Bool
    public var isLocked: Bool
    public var allowedWhileLocked: Set<NotchActivityID>

    public init(
        id: String,
        isOpen: Bool = false,
        isNotchHidden: Bool = false,
        isFullScreen: Bool = false,
        isLocked: Bool = false,
        allowedWhileLocked: Set<NotchActivityID> = []
    ) {
        self.id = id
        self.isOpen = isOpen
        self.isNotchHidden = isNotchHidden
        self.isFullScreen = isFullScreen
        self.isLocked = isLocked
        self.allowedWhileLocked = allowedWhileLocked
    }

    fileprivate func allows(_ request: NotchRequest) -> Bool {
        if isLocked && !allowedWhileLocked.contains(request.id) { return false }
        return switch request.visibility {
        case .always: true
        case .unlessNotchHidden: !isNotchHidden
        case .neverInFullScreen: !isNotchHidden && !isFullScreen
        }
    }
}

public struct NotchMoment: Sendable {
    public let date: Date
    public let awakeTime: TimeInterval

    public init(date: Date, awakeTime: TimeInterval) {
        self.date = date
        self.awakeTime = awakeTime
    }
}

public enum NotchEndReason: Sendable {
    case expired, skipped, waitedTooLong
}

public enum NotchEvent: Equatable, Sendable {
    case shown(NotchActivityID)
    case ended(NotchActivityID, NotchEndReason)
}

public struct NotchSlotLayout: Equatable, Sendable {
    public let wings: NotchActivityID?
    public let sharedTimer: NotchActivityID?
    public let row: NotchActivityID?
    public let header: NotchActivityID?
    public let blocksHoverOpen: Bool

    public init(
        wings: NotchActivityID?,
        sharedTimer: NotchActivityID?,
        row: NotchActivityID?,
        header: NotchActivityID?,
        blocksHoverOpen: Bool
    ) {
        self.wings = wings
        self.sharedTimer = sharedTimer
        self.row = row
        self.header = header
        self.blocksHoverOpen = blocksHoverOpen
    }

    fileprivate var visibleIDs: [NotchActivityID] {
        [wings, sharedTimer, row, header].compactMap { $0 }
    }
}

public struct NotchSlot: Sendable {
    private struct Entry: Sendable {
        let request: NotchRequest
        var visibleSince: TimeInterval?
        var isAnnounced = false

        func remainingTime(at now: NotchMoment) -> TimeInterval? {
            if let visibleSince {
                guard case .seconds(let duration) = request.lifetime else { return nil }
                return visibleSince + duration - now.awakeTime
            }
            guard case .wait(let until?) = request.whenBlocked else { return nil }
            return until.timeIntervalSince(now.date)
        }
    }

    private var entries: [Entry] = []

    public init() {}

    public mutating func post(_ request: NotchRequest, at now: NotchMoment) {
        guard let index = entries.firstIndex(where: { $0.request.id == request.id }) else {
            entries.append(Entry(request: request))
            return
        }
        let old = entries[index]
        let entry = Entry(request: request, visibleSince: old.visibleSince.map { _ in now.awakeTime })
        if request.priority == .timely && old.request.priority == .timely {
            entries[index] = entry
        } else {
            entries.remove(at: index)
            entries.append(entry)
        }
    }

    public mutating func withdraw(_ id: NotchActivityID) {
        entries.removeAll { $0.request.id == id }
    }

    public mutating func update(screens: [NotchScreen], at now: NotchMoment) -> [NotchEvent] {
        var events: [NotchEvent] = []
        var count: Int
        repeat {
            events += endDue(at: now)
            count = entries.count
            events += applyVisibility(on: screens, at: now)
            events += endDue(at: now)
        } while entries.count < count
        return events
    }

    public func layout(on screen: NotchScreen) -> NotchSlotLayout {
        let allowed = entries.map(\.request).filter(screen.allows)
        var wings, sharedTimer, row, header: NotchRequest?
        if screen.isOpen {
            header = winner(of: allowed.filter { $0.places.contains(.header) })
        } else {
            let beside = allowed.filter { $0.places.contains(.wings) }
            wings = winner(of: beside)
            if wings?.priority == .nowPlaying {
                sharedTimer = beside.last { $0.priority == .timer && $0.isActive }
            }
            row = winner(of: allowed.filter { request in
                guard request.places.contains(.row) else { return false }
                if request.places.contains(.wings) && request.id != wings?.id { return false }
                guard let wings, wings.priority >= .timely else { return true }
                return request.priority >= .timely
            })
        }
        return NotchSlotLayout(
            wings: wings?.id,
            sharedTimer: sharedTimer?.id,
            row: row?.id,
            header: header?.id,
            blocksHoverOpen: [wings, sharedTimer, row, header].contains { $0?.blocksHoverOpen == true }
        )
    }

    public func delayUntilNextChange(at now: NotchMoment) -> TimeInterval? {
        entries.compactMap { $0.remainingTime(at: now) }.min().map { max(0, $0) }
    }

    private func winner(of requests: [NotchRequest]) -> NotchRequest? {
        guard let highest = requests.map(\.priority).max() else { return nil }
        let level = requests.filter { $0.priority == highest }
        if highest == .timely { return level.first }
        return level.last(where: \.isActive) ?? level.last
    }

    private mutating func endDue(at now: NotchMoment) -> [NotchEvent] {
        end { entry in
            guard let remaining = entry.remainingTime(at: now), remaining <= 0 else { return nil }
            return entry.visibleSince == nil ? .waitedTooLong : .expired
        }
    }

    private mutating func applyVisibility(on screens: [NotchScreen], at now: NotchMoment) -> [NotchEvent] {
        let visible = Set(screens.flatMap { layout(on: $0).visibleIDs })
        var events = end { entry in
            entry.request.whenBlocked == .skip && !visible.contains(entry.request.id) ? .skipped : nil
        }
        for index in entries.indices {
            let id = entries[index].request.id
            guard visible.contains(id) else {
                entries[index].visibleSince = nil
                entries[index].isAnnounced = false
                continue
            }
            entries[index].visibleSince = entries[index].visibleSince ?? now.awakeTime
            if !entries[index].isAnnounced {
                entries[index].isAnnounced = true
                events.append(.shown(id))
            }
        }
        return events
    }

    private mutating func end(_ reason: (Entry) -> NotchEndReason?) -> [NotchEvent] {
        var events: [NotchEvent] = []
        entries.removeAll { entry in
            guard let reason = reason(entry) else { return false }
            events.append(.ended(entry.request.id, reason))
            return true
        }
        return events
    }
}

import Foundation

public enum QuranItem: Hashable, Codable, Sendable {
    case station(QuranStation.ID), surah(reciter: Reciter.ID, number: Int)

    public var isLive: Bool {
        if case .station = self { true } else { false }
    }
}

public struct QuranSession: Equatable, Sendable {
    public enum Phase: Equatable, Sendable {
        case idle, connecting, playing, stopped, failed
    }

    public enum Effect: Equatable, Sendable {
        case open(QuranItem, at: TimeInterval, attempt: Int), closeStream, pause, resume
        case retry(after: TimeInterval, attempt: Int), takeSlot, releaseSlot
    }

    private enum Stream {
        case closed, opening, started
    }

    private enum Wait {
        case retry, adhan
    }

    private static let retryDelays: [TimeInterval] = [3, 9, 18]
    private static let steadyPlaying: TimeInterval = 30

    public private(set) var item: QuranItem?
    public private(set) var phase = Phase.idle
    public private(set) var attempt = 0
    private var place: TimeInterval = 0
    private var playedFrom: TimeInterval = 0
    private var stream = Stream.closed
    private var wait: Wait?
    private var retries = 0
    private var hasSlot = false
    private var adhanIsSounding = false

    public init() {}

    public var isActive: Bool {
        phase == .connecting || phase == .playing
    }

    public mutating func choose(_ newItem: QuranItem, adhanSounds: Bool) -> [Effect] {
        if adhanSounds { adhanIsSounding = true }
        guard newItem != item else {
            return isActive ? halt(as: .stopped) : start()
        }
        let closing = closeStream()
        item = newItem
        place = 0
        return takeSlot() + closing + begin()
    }

    public mutating func play(adhanSounds: Bool) -> [Effect] {
        guard item != nil, !isActive else { return [] }
        if adhanSounds { adhanIsSounding = true }
        return start()
    }

    public mutating func adhanBegan(at place: TimeInterval) -> [Effect] {
        adhanIsSounding = true
        guard isActive, wait != .adhan else { return [] }
        remember(place)
        let effects = halt(as: .connecting)
        wait = .adhan
        return effects
    }

    public mutating func adhanEnded(resume: Bool) -> [Effect] {
        adhanIsSounding = false
        guard wait == .adhan else { return [] }
        return resume ? begin() : halt(as: .stopped)
    }

    public mutating func stop(at place: TimeInterval) -> [Effect] {
        guard isActive else { return [] }
        remember(place)
        return halt(as: .stopped)
    }

    public mutating func engineStarted(attempt: Int) {
        guard attempt == self.attempt, stream == .opening else { return }
        stream = .started
        phase = .playing
    }

    public mutating func seeked(from oldPlace: TimeInterval, to newPlace: TimeInterval) {
        guard stream == .started, oldPlace.isFinite, newPlace.isFinite else { return }
        playedFrom += newPlace - oldPlace
    }

    public mutating func engineFailed(attempt: Int, at place: TimeInterval) -> [Effect] {
        guard attempt == self.attempt, stream != .closed else { return [] }
        if stream == .started, place - playedFrom >= Self.steadyPlaying { retries = 0 }
        remember(place)
        let closing = closeStream()
        guard isActive, wait == nil else { return closing }
        guard retries < Self.retryDelays.count else {
            phase = .failed
            return closing
        }
        let delay = Self.retryDelays[retries]
        retries += 1
        wait = .retry
        phase = .connecting
        return closing + [.retry(after: delay, attempt: attempt)]
    }

    public mutating func retryDue(attempt: Int) -> [Effect] {
        guard attempt == self.attempt, wait == .retry else { return [] }
        return open()
    }

    public mutating func reachedEnd(attempt: Int) -> [Effect] {
        guard attempt == self.attempt, stream != .closed, let item else { return [] }
        guard !item.isLive else { return engineFailed(attempt: attempt, at: 0) }
        let closing = closeStream()
        self.item = nil
        place = 0
        wait = nil
        phase = .idle
        return closing + releaseSlot()
    }

    public mutating func otherMusicStarted(at place: TimeInterval) -> [Effect] {
        guard hasSlot else { return [] }
        return stop(at: place) + releaseSlot()
    }

    private mutating func start() -> [Effect] {
        takeSlot() + begin()
    }

    private mutating func begin() -> [Effect] {
        retries = 0
        guard !adhanIsSounding else {
            wait = .adhan
            phase = .connecting
            return []
        }
        guard stream == .closed else {
            wait = nil
            phase = .playing
            return [.resume]
        }
        return open()
    }

    private mutating func open() -> [Effect] {
        guard let item else { return [] }
        attempt += 1
        wait = nil
        stream = .opening
        playedFrom = place
        phase = .connecting
        return [.open(item, at: place, attempt: attempt)]
    }

    private mutating func halt(as newPhase: Phase) -> [Effect] {
        let wasPlaying = phase == .playing
        wait = nil
        phase = newPhase
        guard stream == .started, item?.isLive == false else { return closeStream() }
        return wasPlaying ? [.pause] : []
    }

    private mutating func closeStream() -> [Effect] {
        guard stream != .closed else { return [] }
        stream = .closed
        return [.closeStream]
    }

    private mutating func takeSlot() -> [Effect] {
        guard !hasSlot else { return [] }
        hasSlot = true
        return [.takeSlot]
    }

    private mutating func releaseSlot() -> [Effect] {
        guard hasSlot else { return [] }
        hasSlot = false
        return [.releaseSlot]
    }

    private mutating func remember(_ newPlace: TimeInterval) {
        guard stream == .started, item?.isLive == false, newPlace.isFinite else { return }
        place = max(0, newPlace)
    }
}

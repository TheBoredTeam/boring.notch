import Foundation

public struct NowPlayingClock: Equatable, Sendable {
    public private(set) var place: TimeInterval = 0
    public private(set) var date = Date.distantPast
    public private(set) var rate: Double = 1
    public private(set) var isPlaying = false
    private var reportedPlace: TimeInterval = 0

    public init() {}

    public func position(at date: Date) -> TimeInterval {
        isPlaying ? place + date.timeIntervalSince(self.date) * rate : place
    }

    public mutating func update(
        _ times: NowPlayingTimes, isPlaying: Bool?, rate: Double?, isPartial: Bool, now: Date
    ) {
        let newRate = rate ?? (isPartial ? self.rate : 1)
        let willPlay = isPlaying ?? (isPartial ? self.isPlaying : false)
        if !isPartial || times.elapsedTime != nil || times.timestamp != nil {
            reportedPlace = times.elapsedTime ?? (isPartial ? reportedPlace : 0)
            place = reportedPlace
            date = times.timestamp ?? now
        } else if willPlay != self.isPlaying || newRate != self.rate {
            place = max(0, position(at: now))
            date = now
        }
        self.rate = newRate
        self.isPlaying = willPlay
    }
}

import Foundation

public struct PlaybackClock: Equatable, Sendable {
    private static let largestLead: TimeInterval = 0.5
    private static let largestDelay: TimeInterval = 0.05

    public private(set) var corrections = 0
    public private(set) var rate: Double
    private var place: TimeInterval
    private var date: Date

    public init(place: TimeInterval, rate: Double, at date: Date) {
        self.place = place
        self.rate = rate
        self.date = date
    }

    public func place(at date: Date) -> TimeInterval {
        place + max(date.timeIntervalSince(self.date), 0) * rate
    }

    public mutating func report(place reported: TimeInterval, rate: Double, at date: Date) {
        let expected = self.place(at: date)
        let isOff = reported - expected > Self.largestDelay || expected - reported > Self.largestLead
        place = isOff ? reported : expected
        corrections += isOff ? 1 : 0
        self.rate = rate
        self.date = date
    }
}

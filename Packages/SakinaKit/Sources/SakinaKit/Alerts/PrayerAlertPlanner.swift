import Foundation

public enum PrayerAlert: Equatable, Sendable {
    case adhan(PrayerEvent)
    case silent(PrayerEvent)
    case lateNotice(PrayerEvent)

    public var event: PrayerEvent {
        switch self {
        case .adhan(let event), .silent(let event), .lateNotice(let event): event
        }
    }
}

public struct PrayerAlertPlanner: Sendable {
    public static let adhanTolerance: TimeInterval = 60
    public static let noticeWindow: TimeInterval = 24 * 60 * 60

    private static let wakeTolerance: TimeInterval = 5
    private static let samePrayerWindow: TimeInterval = 12 * 60 * 60
    private static let samePlaceDistance: Double = 100
    private static let rememberedAlerts = 16

    private struct AlertedPrayer: Sendable {
        let event: PrayerEvent
        let location: PrayerLocation
    }

    private var scheduler: PrayerScheduler?
    private var checkedUntil: Date
    private var isAsleep = false
    private var alerted: [AlertedPrayer] = []

    public init(scheduler: PrayerScheduler?, now: Date) {
        self.scheduler = scheduler
        checkedUntil = now
    }

    public func nextFireDate(after now: Date) -> Date? {
        isAsleep ? nil : scheduler?.next(after: now)?.time
    }

    public mutating func timerFired(at now: Date) -> [PrayerAlert] {
        settle(at: now, reportsLate: true)
    }

    public mutating func clockChanged(at now: Date) -> [PrayerAlert] {
        settle(at: now, reportsLate: false)
    }

    public mutating func sleep() {
        isAsleep = true
    }

    public mutating func wake(at now: Date) -> [PrayerAlert] {
        isAsleep = false
        return settle(at: now, reportsLate: true, tolerance: Self.wakeTolerance)
    }

    public mutating func reschedule(_ newScheduler: PrayerScheduler?, at now: Date) -> [PrayerAlert] {
        defer { scheduler = newScheduler }
        return settle(at: now, reportsLate: true)
    }

    private mutating func settle(
        at now: Date,
        reportsLate: Bool,
        tolerance: TimeInterval = adhanTolerance
    ) -> [PrayerAlert] {
        guard !isAsleep else { return [] }
        defer { checkedUntil = now }
        guard let scheduler else { return [] }
        let start = max(checkedUntil, now.addingTimeInterval(-Self.noticeWindow))
        let location = scheduler.location
        let due = scheduler.missed(from: start, to: now).filter { !wasAlerted($0, at: location) }
        let alerts = due.compactMap { event -> PrayerAlert? in
            if event == due.last, now.timeIntervalSince(event.time) <= tolerance {
                return .adhan(event)
            }
            return reportsLate ? .lateNotice(event) : nil
        }
        alerted += alerts.map { AlertedPrayer(event: $0.event, location: location) }
        alerted = alerted.suffix(Self.rememberedAlerts)
        return alerts
    }

    private func wasAlerted(_ event: PrayerEvent, at location: PrayerLocation) -> Bool {
        alerted.contains {
            $0.event.prayer == event.prayer
                && abs($0.event.time.timeIntervalSince(event.time)) < Self.samePrayerWindow
                && $0.location.kilometers(to: location) <= Self.samePlaceDistance
        }
    }
}

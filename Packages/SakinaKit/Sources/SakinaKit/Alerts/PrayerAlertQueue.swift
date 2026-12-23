import Foundation

public struct PrayerAlertQueue: Equatable, Sendable {
    public static let noticeDuration: TimeInterval = 30

    private struct SilentAlert: Equatable, Sendable {
        let event: PrayerEvent
        var shownAt: Date?

        func isLate(at now: Date) -> Bool {
            guard now.timeIntervalSince(event.time) > PrayerAlertPlanner.adhanTolerance else { return false }
            guard let shownAt else { return true }
            return !(0..<PrayerAlertQueue.noticeDuration).contains(now.timeIntervalSince(shownAt))
        }
    }

    private var adhan: PrayerEvent?
    private var silentAlerts: [SilentAlert] = []
    private var lateNotices: [PrayerEvent] = []

    public init() {}

    public var current: PrayerAlert? {
        adhan.map(PrayerAlert.adhan)
            ?? silentAlerts.first.map { .silent($0.event) }
            ?? lateNotices.first.map(PrayerAlert.lateNotice)
    }

    public mutating func add(_ alert: PrayerAlert) {
        switch alert {
        case .adhan(let event): adhan = event
        case .silent(let event): silentAlerts.append(SilentAlert(event: event))
        case .lateNotice(let event): lateNotices.append(event)
        }
    }

    public mutating func show(_ alert: PrayerAlert, at now: Date) {
        expireSilentAlerts(at: now)
        guard
            case .silent(let event) = alert,
            let index = silentAlerts.firstIndex(where: { $0.event == event && $0.shownAt == nil })
        else { return }
        silentAlerts[index].shownAt = now
    }

    public mutating func expireSilentAlerts(at now: Date) {
        let late = silentAlerts.filter { $0.isLate(at: now) }
        guard !late.isEmpty else { return }
        silentAlerts.removeAll { $0.isLate(at: now) }
        lateNotices = (lateNotices + late.map(\.event)).sorted { $0.time < $1.time }
    }

    public mutating func dismiss(_ alert: PrayerAlert) {
        switch alert {
        case .adhan(let event):
            if adhan == event { adhan = nil }
        case .silent(let event):
            silentAlerts.removeAll { $0.event == event }
        case .lateNotice(let event):
            lateNotices.removeAll { $0 == event }
        }
    }
}

public enum PrayerAlertMode: String, CaseIterable, Sendable {
    case adhan, silent, off

    public func alert(for planned: PrayerAlert) -> PrayerAlert? {
        switch (self, planned) {
        case (.off, _): nil
        case (.silent, .adhan(let event)): .silent(event)
        case (.adhan, _), (.silent, _): planned
        }
    }
}

extension PrayerAlertPlanner {
    public mutating func alerts(
        mode: (SakinaPrayer) -> PrayerAlertMode,
        after trigger: (inout PrayerAlertPlanner) -> [PrayerAlert]
    ) -> [PrayerAlert] {
        trigger(&self).compactMap { mode($0.event.prayer).alert(for: $0) }
    }
}

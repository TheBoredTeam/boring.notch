import Defaults
import Foundation
import Observation
import SakinaKit

@MainActor
@Observable
final class PrayerViewModel {
    struct Row: Equatable, Identifiable {
        let prayer: SakinaPrayer
        let time: String
        let isCurrent: Bool

        var id: SakinaPrayer { prayer }
    }

    struct Day: Equatable {
        let hijriDate: String
        let city: String
        let method: String
        let next: PrayerEvent
        let nextTime: String
        let rows: [Row]
    }

    enum State: Equatable {
        case needsCity
        case unavailable
        case ready(Day)
    }

    private struct Inputs: Equatable {
        let configuration: PrayerConfiguration?
        let hijriDayOffset: Int
        let region: Locale
    }

    private(set) var state = State.needsCity
    private(set) var countdown = ""

    @ObservationIgnored private var inputs: Inputs?
    @ObservationIgnored private var validity: Range<Date>?

    init() {
        refresh(at: .now)
    }

    init(configuration: PrayerConfiguration?, now: Date) {
        update(for: Inputs(configuration: configuration, hijriDayOffset: 0, region: .current), at: now)
    }

    func run() async {
        while !Task.isCancelled {
            let now = Date.now
            refresh(at: now)
            let fraction = now.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1)
            try? await Task.sleep(for: .seconds(1 - fraction))
        }
    }

    private func refresh(at now: Date) {
        update(
            for: Inputs(
                configuration: .current,
                hijriDayOffset: Defaults[.hijriDayOffset],
                region: .current
            ),
            at: now
        )
    }

    private func update(for newInputs: Inputs, at now: Date) {
        if newInputs != inputs || validity?.contains(now) != true {
            inputs = newInputs
            rebuild(for: newInputs, at: now)
        }
        if case .ready(let day) = state, let text = newInputs.configuration?.timeText {
            countdown = text.countdown(day.next.time.timeIntervalSince(now))
        }
    }

    private func rebuild(for inputs: Inputs, at now: Date) {
        guard let configuration = inputs.configuration else {
            validity = now..<Date.distantFuture
            state = .needsCity
            return
        }

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = configuration.timeZone
        let midnight = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now))
            ?? now.addingTimeInterval(60)

        let scheduler = configuration.scheduler
        guard let next = scheduler.next(after: now) else {
            validity = now..<max(now, midnight)
            state = .unavailable
            return
        }

        let text = configuration.timeText
        let times = scheduler.today(at: now).times
        let active = scheduler.active(at: now)
        let changes = [next.time, midnight, times[.sunrise]].compactMap { $0 }.filter { $0 > now }
        validity = now..<(changes.min() ?? next.time)
        state = .ready(Day(
            hijriDate: HijriDate.string(
                for: now,
                timeZone: configuration.timeZone,
                locale: text.locale,
                dayOffset: inputs.hijriDayOffset
            ),
            city: CityCatalog.name(for: configuration.location),
            method: configuration.settings.preset.title,
            next: next,
            nextTime: text.time(next.time),
            rows: SakinaPrayer.allCases.map { prayer in
                Row(
                    prayer: prayer,
                    time: times[prayer].map(text.shortTime) ?? "–",
                    isCurrent: prayer == active
                )
            }
        ))
    }
}

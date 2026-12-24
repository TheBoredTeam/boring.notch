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
        let isOpen: Bool

        var id: SakinaPrayer { prayer }
    }

    struct Day: Equatable {
        let worshipDay: WorshipDay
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

    @ObservationIgnored private let services: WorshipServices
    @ObservationIgnored private var inputs: Inputs?
    @ObservationIgnored private var validity: Range<Date>?

    init(services: WorshipServices) {
        self.services = services
        refresh(at: services.currentDate())
    }

    func run() async {
        while !Task.isCancelled {
            let now = services.currentDate()
            refresh(at: now)
            let fraction = now.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1)
            try? await Task.sleep(for: .seconds(1 - fraction))
        }
    }

    private func refresh(at now: Date) {
        update(
            for: Inputs(
                configuration: services.configuration,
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

        let clock = services.clock
        let scheduler = configuration.scheduler
        let change = clock.nextChange(after: now)
        guard let next = scheduler.next(after: now), let day = clock.times(at: now) else {
            validity = now..<change
            state = .unavailable
            return
        }

        let text = configuration.timeText
        let active = scheduler.active(at: now)
        let openPrayers = clock.openPrayers(at: now)
        let sunrise = day.times[.sunrise].flatMap { $0 > now ? $0 : nil }
        validity = now..<min(change, sunrise ?? change)
        state = .ready(Day(
            worshipDay: clock.day(at: now),
            hijriDate: HijriDate.string(
                for: noon(of: day.day, in: configuration.timeZone) ?? now,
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
                    time: day.times[prayer].map(text.shortTime) ?? "–",
                    isCurrent: prayer == active,
                    isOpen: openPrayers.contains(prayer)
                )
            }
        ))
    }

    private func noon(of day: DateComponents, in timeZone: TimeZone) -> Date? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar.date(from: DateComponents(year: day.year, month: day.month, day: day.day, hour: 12))
    }
}

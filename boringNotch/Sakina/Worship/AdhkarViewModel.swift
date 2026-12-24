import Observation
import SakinaKit

@MainActor
@Observable
final class AdhkarViewModel {
    private static let pauseAfterFullCount = Duration.milliseconds(600)

    private(set) var set: AdhkarSetID
    private var reading = AdhkarReading()

    @ObservationIgnored private let services: WorshipServices
    @ObservationIgnored private let worshipState: WorshipNotchState
    @ObservationIgnored private var pause: Task<Void, Never>?

    init(services: WorshipServices, worshipState: WorshipNotchState) {
        self.services = services
        self.worshipState = worshipState
        set = Self.openingSet(services: services, worshipState: worshipState)
    }

    var session: AdhkarSession {
        reading.session(at: place, in: services.store)
    }

    var isFinished: Bool {
        reading.isFinished(at: place, in: services.store)
    }

    var startsAgainAtNextPrayer: Bool {
        place.prayer != nil
    }

    func open() {
        show(Self.openingSet(services: services, worshipState: worshipState))
    }

    func choose(_ set: AdhkarSetID) {
        worshipState.chosenAdhkarSet = set
        show(set)
    }

    func count() {
        guard let step = session.current else { return }
        services.refresh()
        guard reading.count(step.id, at: place, in: services.store) else { return }
        pause?.cancel()
        pause = Task { [weak self] in
            try? await Task.sleep(for: Self.pauseAfterFullCount)
            guard !Task.isCancelled, let self else { return }
            reading.moveOn(at: place, in: services.store)
        }
    }

    func back() {
        reading.back(at: place, in: services.store)
    }

    func forward() {
        reading.forward(at: place, in: services.store)
    }

    func startAgain() {
        let shownPlace = place
        services.refresh()
        guard place == shownPlace else { return }
        reading.startAgain(at: place, in: services.store)
    }

    private static func openingSet(services: WorshipServices, worshipState: WorshipNotchState) -> AdhkarSetID {
        worshipState.chosenAdhkarSet ?? services.clock.openingSet(at: services.currentDate())
    }

    private func show(_ newSet: AdhkarSetID) {
        guard newSet != set else { return }
        set = newSet
        reading = AdhkarReading()
    }

    private var place: AdhkarPlace {
        services.clock.place(of: set, at: services.now)
    }
}

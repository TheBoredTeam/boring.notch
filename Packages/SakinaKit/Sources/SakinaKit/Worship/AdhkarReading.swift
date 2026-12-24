@MainActor
public struct AdhkarReading {
    private struct Position {
        let place: AdhkarPlace
        let step: DhikrStep.ID
        var wasJustFilled = false
    }

    private var position: Position?

    public init() {}

    public func session(at place: AdhkarPlace, in store: WorshipStore) -> AdhkarSession {
        store.session(at: place, showing: position(at: place)?.step)
    }

    public func isFinished(at place: AdhkarPlace, in store: WorshipStore) -> Bool {
        position(at: place) == nil && session(at: place, in: store).isComplete
    }

    public mutating func count(_ step: DhikrStep.ID, at place: AdhkarPlace, in store: WorshipStore) -> Bool {
        var session = store.session(at: place, showing: step)
        guard session.current?.id == step, !session.isCurrentFull else { return false }
        _ = session.tap()
        store.setCounts(session.counts, at: place)
        let isFull = store.session(at: place, showing: step).isCurrentFull
        position = Position(place: place, step: step, wasJustFilled: isFull)
        return isFull
    }

    public mutating func moveOn(at place: AdhkarPlace, in store: WorshipStore) {
        guard position(at: place)?.wasJustFilled == true else { return }
        if session(at: place, in: store).isComplete {
            position = nil
        } else {
            move(at: place, in: store) { $0.moveOn() }
        }
    }

    public mutating func back(at place: AdhkarPlace, in store: WorshipStore) {
        move(at: place, in: store) { $0.back() }
    }

    public mutating func forward(at place: AdhkarPlace, in store: WorshipStore) {
        let session = session(at: place, in: store)
        if session.isLast, session.isComplete {
            position = nil
        } else {
            move(at: place, in: store) { $0.forward() }
        }
    }

    public mutating func startAgain(at place: AdhkarPlace, in store: WorshipStore) {
        store.setCounts([:], at: place)
        position = nil
    }

    private func position(at place: AdhkarPlace) -> Position? {
        position?.place == place ? position : nil
    }

    private mutating func move(
        at place: AdhkarPlace, in store: WorshipStore, _ change: (inout AdhkarSession) -> Void
    ) {
        var session = session(at: place, in: store)
        change(&session)
        position = session.current.map { Position(place: place, step: $0.id) }
    }
}

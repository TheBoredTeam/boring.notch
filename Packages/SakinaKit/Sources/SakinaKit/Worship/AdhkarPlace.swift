import Foundation

public struct AdhkarPlace: Equatable, Sendable {
    public let set: AdhkarSetID
    public let prayer: SakinaPrayer?
    public let day: WorshipDay
}

extension WorshipClock {
    public func place(of set: AdhkarSetID, at now: Date) -> AdhkarPlace {
        AdhkarPlace(set: set, prayer: set == .afterPrayer ? latestPrayer(at: now) : nil, day: day(at: now))
    }
}

extension WorshipStore {
    func session(at place: AdhkarPlace, showing step: DhikrStep.ID? = nil) -> AdhkarSession {
        AdhkarSession(
            steps: steps(at: place),
            counts: counts(in: place.set, after: place.prayer, on: place.day),
            showing: step
        )
    }

    func setCounts(_ counts: [String: Int], at place: AdhkarPlace) {
        setCounts(counts, in: place.set, after: place.prayer, on: place.day)
    }

    private func steps(at place: AdhkarPlace) -> [DhikrStep] {
        guard place.set == .mine else { return AdhkarLibrary.steps(in: place.set, after: place.prayer) }
        return customAdhkar(on: place.day).map {
            DhikrStep(id: $0.id.uuidString, text: $0.text, count: $0.count)
        }
    }
}

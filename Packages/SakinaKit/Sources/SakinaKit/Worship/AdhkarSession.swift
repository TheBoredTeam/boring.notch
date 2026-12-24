public struct AdhkarSession: Equatable, Sendable {
    private let steps: [DhikrStep]
    public private(set) var index: Int
    public private(set) var counts: [String: Int]

    public init(steps: [DhikrStep], counts: [String: Int], showing step: DhikrStep.ID? = nil) {
        var kept: [String: Int] = [:]
        for step in steps {
            guard let count = counts[step.id] else { continue }
            kept[step.id] = min(max(count, 0), step.count)
        }
        self.steps = steps
        self.counts = kept
        index = steps.firstIndex { $0.id == step }
            ?? steps.firstIndex { kept[$0.id, default: 0] < $0.count }
            ?? max(steps.count - 1, 0)
    }

    public var stepCount: Int { steps.count }

    public var isFirst: Bool { index == 0 }

    public var isLast: Bool { index >= steps.count - 1 }

    public var current: DhikrStep? {
        steps.indices.contains(index) ? steps[index] : nil
    }

    public var isCurrentFull: Bool {
        current.map(isFull) ?? false
    }

    public var isComplete: Bool {
        !steps.isEmpty && steps.allSatisfy(isFull)
    }

    public mutating func tap() -> Bool {
        guard let current, !isFull(current) else { return false }
        counts[current.id, default: 0] += 1
        return isFull(current)
    }

    public mutating func forward() {
        if !isLast { index += 1 }
    }

    public mutating func back() {
        if !isFirst { index -= 1 }
    }

    public mutating func moveOn() {
        let unfinished = steps.indices.filter { !isFull(steps[$0]) }
        index = unfinished.first { $0 > index } ?? unfinished.first ?? index
    }

    private func isFull(_ step: DhikrStep) -> Bool {
        counts[step.id, default: 0] >= step.count
    }
}

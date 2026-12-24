public enum TasbeehTarget: Int, CaseIterable, Codable, Sendable {
    case thirtyThree = 33, hundred = 100, none = 0
}

public struct Tasbeeh: Codable, Equatable, Sendable {
    public var target: TasbeehTarget
    public private(set) var count: Int
    public private(set) var total: Int

    public init(target: TasbeehTarget) {
        self.target = target
        count = 0
        total = 0
    }

    public mutating func tap() {
        let isRingDone = target.rawValue > 0 && count >= target.rawValue
        count = isRingDone ? 1 : count + 1
        total += 1
    }

    public mutating func reset() {
        count = 0
    }
}

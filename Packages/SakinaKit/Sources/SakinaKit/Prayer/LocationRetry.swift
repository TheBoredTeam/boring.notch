public struct LocationRetry: Sendable {
    private static let delays: [Duration] = [.seconds(60), .seconds(300), .seconds(900)]

    private static let refreshInterval: Duration = .seconds(3600)

    private var failures = 0

    public init() {}

    public mutating func delayAfterSuccess() -> Duration {
        reset()
        return Self.refreshInterval
    }

    public mutating func delayAfterFailure() -> Duration {
        defer { failures += 1 }
        return Self.delays[min(failures, Self.delays.count - 1)]
    }

    public mutating func reset() {
        failures = 0
    }
}

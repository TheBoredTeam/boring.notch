public struct PlaybackHandover: Sendable {
    private let ownBundleID: String
    private var sourceWasQuiet: Bool? = false

    public init(ownBundleID: String) {
        self.ownBundleID = ownBundleID
    }

    public mutating func tookSlot(sourceIsPlaying: Bool) {
        sourceWasQuiet = !sourceIsPlaying
    }

    public var awaitsFirstReport: Bool { sourceWasQuiet == nil }

    public mutating func sourceChanged(isRunning: Bool) {
        sourceWasQuiet = isRunning ? nil : true
    }

    public mutating func sourceReported(bundleID: String, isPlaying: Bool) -> Bool {
        guard isPlaying, bundleID != ownBundleID else {
            sourceWasQuiet = true
            return false
        }
        defer { sourceWasQuiet = false }
        return sourceWasQuiet == true
    }
}

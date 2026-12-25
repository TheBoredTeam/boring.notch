import Foundation

public struct LineSplitter: Sendable {
    private static let newline = UInt8(ascii: "\n")

    private var rest = Data()

    public init() {}

    public mutating func append(_ data: Data) -> [Data] {
        var parts = data.split(separator: Self.newline, omittingEmptySubsequences: false).map { Data($0) }
        let last = parts.removeLast()
        guard !parts.isEmpty else {
            rest.append(last)
            return []
        }
        parts[0] = rest + parts[0]
        rest = last
        return parts.filter { !$0.isEmpty }
    }
}

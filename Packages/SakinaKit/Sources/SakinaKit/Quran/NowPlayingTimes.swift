import Foundation

public struct NowPlayingTimes: Decodable, Equatable, Sendable {
    private enum CodingKeys: CodingKey {
        case duration, durationMicros, elapsedTime, elapsedTimeMicros, timestamp, timestampEpochMicros
    }

    public let duration: TimeInterval?
    public let elapsedTime: TimeInterval?
    public let timestamp: Date?

    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        func seconds(_ key: CodingKeys) throws -> TimeInterval? {
            try values.decodeIfPresent(Double.self, forKey: key).map { $0 / 1_000_000 }
        }
        duration = try seconds(.durationMicros) ?? values.decodeIfPresent(Double.self, forKey: .duration)
        elapsedTime = try seconds(.elapsedTimeMicros) ?? values.decodeIfPresent(Double.self, forKey: .elapsedTime)
        timestamp = try seconds(.timestampEpochMicros).map(Date.init(timeIntervalSince1970:))
            ?? values.decodeIfPresent(String.self, forKey: .timestamp).flatMap { ISO8601DateFormatter().date(from: $0) }
    }
}

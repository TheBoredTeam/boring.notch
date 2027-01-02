import Foundation

public struct CodexTokenDay: Codable, Equatable, Identifiable, Sendable {
    public var id: Date { day }
    public let day: Date
    public let tokens: Int

    public init(day: Date, tokens: Int) {
        self.day = day
        self.tokens = tokens
    }
}

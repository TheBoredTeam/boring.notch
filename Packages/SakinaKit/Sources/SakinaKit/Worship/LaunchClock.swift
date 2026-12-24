#if DEBUG
import Foundation

public struct LaunchClock: Sendable {
    private static let argument = "--now"

    private let offset: TimeInterval

    public init?(arguments: [String], launchedAt launch: Date, timeZone: TimeZone) {
        guard let index = arguments.firstIndex(of: Self.argument), arguments.indices.contains(index + 1) else {
            return nil
        }
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.timeZone = timeZone
        format.dateFormat = "yyyy-MM-dd HH:mm"
        format.isLenient = false
        let text = arguments[index + 1]
        guard let moment = format.date(from: text), format.string(from: moment) == text else { return nil }
        offset = moment.timeIntervalSince(launch)
    }

    public func date(at realDate: Date) -> Date {
        realDate.addingTimeInterval(offset)
    }
}
#endif

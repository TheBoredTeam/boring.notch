import Darwin
import Foundation

public enum UsageProvider: String, CaseIterable, Codable, Identifiable, Sendable {
    case devin, codex, copilot, claude, openRouter, deepSeek
    public var id: Self { self }

    public var title: String {
        switch self {
        case .devin: "Devin"
        case .codex: "Codex"
        case .copilot: "GitHub Copilot"
        case .claude: "Claude Code"
        case .openRouter: "OpenRouter"
        case .deepSeek: "DeepSeek"
        }
    }

    fileprivate var isOriginal: Bool {
        self == .devin || self == .codex || self == .copilot
    }
}

public struct UsageLimit: Codable, Identifiable, Equatable, Sendable {
    public enum Unit: String, Codable, Sendable { case percent, credits, dollars, currency, requests, unlimited }

    public let id: String
    public let title: String
    public let unit: Unit
    public let remaining: Double?
    public let limit: Double?
    public let resetsAt: Date?
    public let currencyCode: String?

    public init(
        id: String, title: String, unit: Unit, remaining: Double? = nil, limit: Double? = nil,
        resetsAt: Date? = nil, currencyCode: String? = nil
    ) {
        self.id = id
        self.title = title
        self.unit = unit
        self.remaining = remaining
        self.limit = limit
        self.resetsAt = resetsAt
        self.currencyCode = currencyCode
    }

    public var meter: Double? {
        guard let remaining, remaining.isFinite, remaining >= 0 else { return nil }
        if unit == .percent { return min(remaining / 100, 1) }
        guard let limit, limit.isFinite, limit > 0 else { return nil }
        return min(remaining / limit, 1)
    }
}

public struct UsageReading: Codable, Identifiable, Equatable, Sendable {
    public enum Issue: String, Codable, Sendable, Error {
        case signIn, toolMissing, rejected, unavailable, unsupported, notConfigured, awaitingData, awaitingGatewayData
    }

    public let provider: UsageProvider
    public let checkedAt: Date
    public let limits: [UsageLimit]
    public let issue: Issue?
    public var id: UsageProvider { provider }

    public init(provider: UsageProvider, checkedAt: Date = .now, limits: [UsageLimit] = [], issue: Issue? = nil) {
        self.provider = provider
        self.checkedAt = checkedAt
        self.limits = limits
        self.issue = issue
    }

    public var isDetected: Bool { issue != .toolMissing && issue != .notConfigured }

    var overview: (limit: UsageLimit?, fraction: Double?) {
        overview(at: nil)
    }

    private func overview(at now: Date?) -> (limit: UsageLimit?, fraction: Double?) {
        var first: UsageLimit?
        for limit in limits {
            if let now, let reset = limit.resetsAt, reset <= now { continue }
            if let fraction = limit.meter { return (limit, fraction) }
            if first == nil { first = limit }
        }
        return (first, nil)
    }

    func liveOverview(at now: Date) -> (limit: UsageLimit?, fraction: Double?, stale: Bool) {
        if provider == .claude {
            let (limit, fraction) = overview
            return (limit, fraction, isStale(at: now))
        }
        guard !limits.isEmpty else { return (nil, nil, false) }
        guard now.timeIntervalSince(checkedAt) < UsageFiles.staleAfter else { return (nil, nil, true) }
        let (limit, fraction) = overview(at: now)
        return (limit, fraction, limit == nil)
    }

    public func isStale(at now: Date) -> Bool {
        !limits.isEmpty && (now.timeIntervalSince(checkedAt) >= UsageFiles.staleAfter
            || limits.contains { $0.resetsAt.map { $0 <= now } ?? false })
    }
}

public struct UsageSnapshot: Codable, Equatable, Sendable {
    public static let version = 1

    public let version: Int
    public let connection: UUID
    public let sequence: UInt64
    public let acknowledgedRequest: UUID?
    public let readings: [UsageReading]
    public let codexTokenDays: [CodexTokenDay]?
    private var additionalReadings: [UsageReading]?

    public var providerReadings: [UsageReading] {
        guard let additionalReadings else { return readings }
        return readings + additionalReadings
    }

    public init(
        connection: UUID, sequence: UInt64 = 0, acknowledgedRequest: UUID? = nil,
        readings: [UsageReading] = [], codexTokenDays: [CodexTokenDay]? = nil
    ) {
        version = Self.version
        self.connection = connection
        self.sequence = sequence
        self.acknowledgedRequest = acknowledgedRequest
        self.codexTokenDays = codexTokenDays
        // Older app builds decode only `readings`, whose provider IDs must remain unchanged.
        self.readings = readings.filter { $0.provider.isOriginal }
        let additional = readings.filter { !$0.provider.isOriginal }
        additionalReadings = additional.isEmpty ? nil : additional
    }

    fileprivate mutating func resolveClaudeStatus(_ resolve: (UsageReading) -> UsageReading) {
        guard version == Self.version,
              let index = additionalReadings?.firstIndex(where: { $0.provider == .claude }),
              let reading = additionalReadings?[index] else { return }
        let updated = resolve(reading)
        if updated != reading { additionalReadings?[index] = updated }
    }
}

public struct UsageRequest: Codable, Sendable {
    public let version: Int
    public let connection: UUID
    public let nonce: UUID
    public let expiresAt: Date
    public let includeCodexTokens: Bool?

    public init(connection: UUID, expiresAt: Date = .now.addingTimeInterval(15), includeCodexTokens: Bool = false) {
        version = UsageSnapshot.version
        self.connection = connection
        nonce = UUID()
        self.expiresAt = expiresAt
        self.includeCodexTokens = includeCodexTokens ? true : nil
    }

    public func isCurrent(for connection: UUID, now: Date = .now) -> Bool {
        version == UsageSnapshot.version && self.connection == connection && expiresAt > now && expiresAt <= now.addingTimeInterval(15)
    }
}

public enum UsageFiles {
    public static let maximumSize = 128 * 1024
    public static let refreshInterval: TimeInterval = 60
    public static let staleAfter: TimeInterval = 6 * 60

    public static let directory: URL? = {
        // Foundation redirects even the current user's named home lookup inside the app sandbox.
        var account = passwd()
        var result: UnsafeMutablePointer<passwd>?
        let capacity = sysconf(_SC_GETPW_R_SIZE_MAX)
        var buffer = [CChar](repeating: 0, count: capacity > 0 ? capacity : 16_384)
        return buffer.withUnsafeMutableBufferPointer { buffer in
            guard getpwuid_r(getuid(), &account, buffer.baseAddress, buffer.count, &result) == 0, result != nil,
                  let path = account.pw_dir, let home = String(validatingCString: path), home.hasPrefix("/") else { return nil }
            return URL(fileURLWithPath: home, isDirectory: true)
                .appendingPathComponent("Library/Application Support/Boring Notch AI Usage/Exchange", isDirectory: true)
        }
    }()

    fileprivate static func requirePrivate(_ fd: Int32, type: mode_t) throws -> stat {
        var info = stat()
        guard fstat(fd, &info) == 0, info.st_uid == getuid(), info.st_mode & mode_t(S_IFMT) == type,
              info.st_mode & 0o077 == 0 else { throw CocoaError(.fileReadNoPermission) }
        if let acl = acl_get_fd_np(fd, ACL_TYPE_EXTENDED) {
            defer { acl_free(UnsafeMutableRawPointer(acl)) }
            var entry: acl_entry_t?
            if acl_get_entry(acl, Int32(ACL_FIRST_ENTRY.rawValue), &entry) == 0 { throw CocoaError(.fileReadNoPermission) }
        } else if errno != ENOENT {
            throw CocoaError(.fileReadNoPermission)
        }
        return info
    }

    public static func privateData(at url: URL, limit: Int = maximumSize) throws -> Data {
        try privateData(from: open(url.path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC), limit: limit)
    }

    fileprivate static func privateData(from fd: Int32, limit: Int) throws -> Data {
        guard fd >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        let file = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        defer { try? file.close() }
        let info = try requirePrivate(fd, type: mode_t(S_IFREG))
        guard info.st_size <= limit,
              let data = try file.read(upToCount: limit + 1), data.count <= limit else {
            throw CocoaError(.fileReadNoPermission)
        }
        return data
    }
}

public final class UsageExchange: @unchecked Sendable {
    private static let claudeStatusFile = "claude-status.json"
    private let descriptor: Int32

    public convenience init(_ url: URL) throws {
        guard url.isFileURL, let expected = UsageFiles.directory,
              url.standardizedFileURL.path == expected.standardizedFileURL.path,
              url.resolvingSymlinksInPath().path == expected.standardizedFileURL.path else {
            throw CocoaError(.fileReadNoPermission)
        }
        try self.init(opening: url)
    }

    init(opening url: URL) throws {
        let fd = open(url.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
        guard fd >= 0 else { throw CocoaError(.fileReadNoPermission) }
        do { _ = try UsageFiles.requirePrivate(fd, type: mode_t(S_IFDIR)) }
        catch { close(fd); throw error }
        descriptor = fd
    }

    deinit { close(descriptor) }

    public func makeObserver() throws -> DispatchSourceFileSystemObject {
        let fd = fcntl(descriptor, F_DUPFD_CLOEXEC, 0)
        guard fd >= 0 else { throw CocoaError(.fileReadUnknown) }
        let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: [.write, .rename, .delete])
        source.setCancelHandler { close(fd) }
        return source
    }

    public func readSnapshot() throws -> UsageSnapshot {
        var snapshot = try read(UsageSnapshot.self, name: "snapshot.json")
        snapshot.resolveClaudeStatus(claudeStatus(for:))
        return snapshot
    }

    public func claudeStatus(for reading: UsageReading) -> UsageReading {
        guard reading.provider == .claude, reading.issue == .awaitingData || reading.issue == .awaitingGatewayData,
              let update = try? read(UsageReading.self, name: Self.claudeStatusFile),
              update.provider == .claude, update.issue == nil, !update.limits.isEmpty else { return reading }
        if reading.issue == .awaitingGatewayData {
            let spend = update.limits.filter { $0.id == "spend" }
            return spend.isEmpty ? reading : UsageReading(provider: .claude, checkedAt: update.checkedAt, limits: spend)
        }
        return update
    }

    public func writeClaudeStatus(_ reading: UsageReading) throws {
        try write(reading, name: Self.claudeStatusFile)
    }

    public func clearClaudeStatus() {
        unlinkat(descriptor, Self.claudeStatusFile, 0)
    }

    public func readRequest() throws -> UsageRequest { try read(UsageRequest.self, name: "refresh.json") }
    public func write(_ snapshot: UsageSnapshot) throws { try write(snapshot, name: "snapshot.json") }
    public func write(_ request: UsageRequest) throws { try write(request, name: "refresh.json") }
    public func revoke(_ nonce: UUID) {
        guard (try? readRequest())?.nonce == nonce else { return }
        unlinkat(descriptor, "refresh.json", 0)
    }

    private func read<T: Decodable>(_ type: T.Type, name: String) throws -> T {
        let fd = openat(descriptor, name, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .millisecondsSince1970
        return try decoder.decode(type, from: UsageFiles.privateData(from: fd, limit: UsageFiles.maximumSize))
    }

    private func write<T: Encodable>(_ value: T, name: String) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .millisecondsSince1970
        let data = try encoder.encode(value)
        guard data.count <= UsageFiles.maximumSize else { throw CocoaError(.fileWriteUnknown) }
        let temporary = ".\(UUID().uuidString).tmp"
        let fd = openat(descriptor, temporary, O_CREAT | O_EXCL | O_WRONLY | O_NOFOLLOW | O_CLOEXEC, mode_t(0o600))
        guard fd >= 0 else { throw CocoaError(.fileWriteUnknown) }
        defer { unlinkat(descriptor, temporary, 0) }
        let file = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        try file.write(contentsOf: data)
        try file.close()
        guard renameat(descriptor, temporary, descriptor, name) == 0 else {
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
    }
}

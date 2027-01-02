import Darwin
import Foundation
import SQLite3

struct QuotaHistorySeries: Equatable, Identifiable, Sendable {
    struct ID: Hashable, Sendable {
        let bucket: String
        let scale: String
    }

    let id: ID
    let title: String

    var isPercentage: Bool { id.scale == "%" }
}

struct QuotaHistoryPoint: Equatable, Identifiable, Sendable {
    var id: Date { observedAt }
    let observedAt: Date
    let value: Double
    let resetsAt: Date?
}

actor QuotaHistoryStore {
    static let retention: TimeInterval = 7 * 24 * 60 * 60

    private let url: URL?
    private var database: Database?

    init(url: URL? = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
        .appendingPathComponent("Boring Notch AI Usage", isDirectory: true)
        .appendingPathComponent("QuotaHistory.sqlite")) {
        self.url = url
    }

    func record(_ readings: [UsageReading], now: Date = .now) throws -> Bool {
        let cutoff = now.addingTimeInterval(-UsageFiles.staleAfter)
        let eligible = readings.filter { $0.issue == nil && $0.checkedAt >= cutoff && $0.checkedAt <= now && !$0.limits.isEmpty }
        guard !eligible.isEmpty else { return false }
        let database = try connection()
        return try database.transaction {
            try prune(database, now: now)
            return try database.statement("""
                INSERT OR IGNORE INTO points(provider, bucket, scale, title, observed, value, resets)
                SELECT ?1, ?2, ?3, ?4, ?5, ?6, ?7
                WHERE NOT EXISTS (SELECT 1 FROM history_state WHERE id = 1 AND cleared_at >= ?5)
                """) { statement in
                var inserted = false
                for reading in eligible {
                    for limit in reading.limits {
                        guard limit.id.utf8.count <= 256, limit.title.utf8.count <= 256,
                              limit.resetsAt.map({ $0 > reading.checkedAt }) ?? true,
                              let sample = Self.sample(for: limit) else { continue }
                        Database.bind(reading.provider.rawValue, at: 1, to: statement)
                        Database.bind(limit.id, at: 2, to: statement)
                        Database.bind(sample.scale, at: 3, to: statement)
                        Database.bind(limit.title, at: 4, to: statement)
                        sqlite3_bind_double(statement, 5, reading.checkedAt.timeIntervalSince1970)
                        sqlite3_bind_double(statement, 6, sample.value)
                        if let reset = limit.resetsAt {
                            sqlite3_bind_double(statement, 7, reset.timeIntervalSince1970)
                        } else {
                            sqlite3_bind_null(statement, 7)
                        }
                        guard sqlite3_step(statement) == SQLITE_DONE else { throw CocoaError(.fileWriteUnknown) }
                        inserted = inserted || sqlite3_changes(database.handle) != 0
                        sqlite3_reset(statement)
                    }
                }
                return inserted
            }
        }
    }

    func series(for provider: UsageProvider, since: Date, now: Date = .now) throws -> [QuotaHistorySeries] {
        guard let database = try existingConnection() else { return [] }
        try prune(database, now: now)
        return try database.statement("""
            SELECT bucket, scale, title, MAX(observed) FROM points
            WHERE provider = ? AND observed >= ?
            GROUP BY bucket, scale ORDER BY MAX(observed) DESC, title
            """) { statement in
            Database.bind(provider.rawValue, at: 1, to: statement)
            sqlite3_bind_double(statement, 2, since.timeIntervalSince1970)
            return try Database.rows(statement) { row in
                QuotaHistorySeries(id: .init(bucket: Database.text(row, 0), scale: Database.text(row, 1)),
                                   title: Database.text(row, 2))
            }
        }
    }

    func points(for provider: UsageProvider, series: QuotaHistorySeries.ID, since: Date) throws -> [QuotaHistoryPoint] {
        guard let database = try existingConnection() else { return [] }
        return try database.statement("""
            SELECT observed, value, resets FROM points
            WHERE provider = ? AND bucket = ? AND scale = ? AND observed >= ? ORDER BY observed
            """) { statement in
            Database.bind(provider.rawValue, at: 1, to: statement)
            Database.bind(series.bucket, at: 2, to: statement)
            Database.bind(series.scale, at: 3, to: statement)
            sqlite3_bind_double(statement, 4, since.timeIntervalSince1970)
            return try Database.rows(statement) { row in
                QuotaHistoryPoint(observedAt: Date(timeIntervalSince1970: sqlite3_column_double(row, 0)),
                                  value: sqlite3_column_double(row, 1),
                                  resetsAt: sqlite3_column_type(row, 2) == SQLITE_NULL ? nil :
                                    Date(timeIntervalSince1970: sqlite3_column_double(row, 2)))
            }
        }
    }

    func clear(now: Date = .now) throws {
        let database = try connection()
        try database.transaction {
            try database.execute("DELETE FROM points")
            // Commit the cutoff with deletion so the reader’s cached snapshot can’t restore old samples.
            try database.statement("""
                INSERT INTO history_state(id, cleared_at) VALUES (1, ?)
                ON CONFLICT(id) DO UPDATE SET cleared_at = MAX(cleared_at, excluded.cleared_at)
                """) { statement in
                sqlite3_bind_double(statement, 1, now.timeIntervalSince1970)
                guard sqlite3_step(statement) == SQLITE_DONE else { throw CocoaError(.fileWriteUnknown) }
            }
        }
    }

    private static func sample(for limit: UsageLimit) -> (scale: String, value: Double)? {
        if let fraction = limit.meter { return ("%", fraction) }
        guard let value = limit.remaining, value.isFinite else { return nil }
        switch limit.unit {
        case .dollars: return ("USD", value)
        case .currency:
            guard let currency = limit.currencyCode else { return nil }
            return (currency, value)
        case .credits, .requests: return (limit.unit.rawValue, value)
        case .percent, .unlimited: return nil
        }
    }

    private func prune(_ database: Database, now: Date) throws {
        try database.statement("DELETE FROM points WHERE observed < ?") { statement in
            sqlite3_bind_double(statement, 1, now.addingTimeInterval(-Self.retention).timeIntervalSince1970)
            guard sqlite3_step(statement) == SQLITE_DONE else { throw CocoaError(.fileWriteUnknown) }
        }
    }

    private func existingConnection() throws -> Database? {
        guard let url, database != nil || FileManager.default.fileExists(atPath: url.path) else { return nil }
        return try connection()
    }

    private func connection() throws -> Database {
        if let database { return database }
        guard let url else { throw CocoaError(.fileNoSuchFile) }
        let database = try Database(url: url)
        try database.execute("""
            PRAGMA secure_delete = ON;
            CREATE TABLE IF NOT EXISTS points (
                provider TEXT NOT NULL, bucket TEXT NOT NULL, scale TEXT NOT NULL, title TEXT NOT NULL,
                observed REAL NOT NULL, value REAL NOT NULL, resets REAL,
                PRIMARY KEY (provider, bucket, scale, observed)
            ) WITHOUT ROWID;
            CREATE INDEX IF NOT EXISTS points_by_time ON points(observed);
            CREATE TABLE IF NOT EXISTS history_state (
                id INTEGER PRIMARY KEY CHECK (id = 1), cleared_at REAL NOT NULL
            );
            """)
        self.database = database
        return database
    }

    private final class Database {
        private static let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        let handle: OpaquePointer

        init(url: URL) throws {
            let directory = url.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                                    attributes: [.posixPermissions: 0o700])
            if !FileManager.default.fileExists(atPath: url.path) {
                guard FileManager.default.createFile(atPath: url.path, contents: nil,
                                                     attributes: [.posixPermissions: 0o600]) else { throw CocoaError(.fileWriteNoPermission) }
            }
            // macOS can report the sandbox’s parent through /var or another system alias.
            // Resolve only that directory, so SQLite can still refuse a symlink at the database file.
            guard let canonicalDirectory = realpath(directory.path, nil) else { throw CocoaError(.fileReadUnknown) }
            defer { free(canonicalDirectory) }
            let path = String(cString: canonicalDirectory) + "/" + url.lastPathComponent
            var handle: OpaquePointer?
            let status = sqlite3_open_v2(path, &handle, SQLITE_OPEN_READWRITE | SQLITE_OPEN_NOFOLLOW, nil)
            guard status == SQLITE_OK, let handle else {
                sqlite3_close(handle)
                throw CocoaError(.fileReadUnknown)
            }
            self.handle = handle
        }

        deinit { sqlite3_close(handle) }

        func execute(_ sql: String) throws {
            guard sqlite3_exec(handle, sql, nil, nil, nil) == SQLITE_OK else { throw CocoaError(.fileWriteUnknown) }
        }

        func transaction<T>(_ work: () throws -> T) throws -> T {
            try execute("BEGIN")
            do {
                let result = try work()
                try execute("COMMIT")
                return result
            } catch {
                try? execute("ROLLBACK")
                throw error
            }
        }

        func statement<T>(_ sql: String, _ run: (OpaquePointer) throws -> T) throws -> T {
            var statement: OpaquePointer?
            guard sqlite3_prepare_v2(handle, sql, -1, &statement, nil) == SQLITE_OK,
                  let statement else { throw CocoaError(.fileReadUnknown) }
            defer { sqlite3_finalize(statement) }
            return try run(statement)
        }

        static func bind(_ text: String, at index: Int32, to statement: OpaquePointer) {
            sqlite3_bind_text(statement, index, text, -1, transient)
        }

        static func text(_ statement: OpaquePointer, _ column: Int32) -> String {
            guard let text = sqlite3_column_text(statement, column) else { return "" }
            return String(cString: text)
        }

        static func rows<T>(_ statement: OpaquePointer, _ decode: (OpaquePointer) -> T) throws -> [T] {
            var result: [T] = []
            while true {
                switch sqlite3_step(statement) {
                case SQLITE_ROW: result.append(decode(statement))
                case SQLITE_DONE: return result
                default: throw CocoaError(.fileReadUnknown)
                }
            }
        }
    }
}

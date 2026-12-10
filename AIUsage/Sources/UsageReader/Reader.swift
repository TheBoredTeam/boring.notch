import Darwin
import Foundation
import UsageSnapshot

@main
struct Reader {
    static func main() async {
        let args = Array(CommandLine.arguments.dropFirst())
        if args == ["--claude-statusline"] {
            // This command is run only by an explicitly configured Claude status line.
            do {
                guard let directory = UsageFiles.directory,
                      let data = try FileHandle.standardInput.read(upToCount: UsageFiles.maximumSize + 1),
                      data.count <= UsageFiles.maximumSize,
                      let reading = try ClaudeQuota.decode(data) else { return }
                try UsageExchange(directory).writeClaudeStatus(reading)
            } catch {
                // Claude may invoke the status line before the reader creates the exchange.
                return
            }
            return
        }
        let once = args.first == "--once"
        let options = once ? Array(args.dropFirst()) : args
        guard options.isEmpty || (options.count == 2 && options[0] == "--devin-credentials" && options[1].hasPrefix("/")) else {
            FileHandle.standardError.write(Data("Usage: boringnotch-usage [--once] [--devin-credentials <absolute-path>], or boringnotch-usage --claude-statusline\n".utf8))
            exit(2)
        }
        signal(SIGPIPE, SIG_IGN)

        do {
            guard let exchange = UsageFiles.directory else { throw CocoaError(.fileReadNoSuchFile) }
            let manager = FileManager.default
            try manager.createDirectory(at: exchange, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            let folder = try UsageExchange(exchange)
            let lock = open(exchange.deletingLastPathComponent().appendingPathComponent("reader.lock").path,
                            O_CREAT | O_RDWR | O_NOFOLLOW | O_CLOEXEC, mode_t(0o600))
            guard lock >= 0 else { throw CocoaError(.fileWriteNoPermission) }
            defer { close(lock) }
            guard flock(lock, LOCK_EX | LOCK_NB) == 0 else { throw CocoaError(.fileWriteFileExists) }
            let neutral = manager.temporaryDirectory.appendingPathComponent("boringnotch-usage-\(UUID().uuidString)", isDirectory: true)
            try manager.createDirectory(at: neutral, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
            defer { try? manager.removeItem(at: neutral) }
            let credential = options.last.map { URL(fileURLWithPath: $0) }
            if once {
                var readings: [UsageReading] = []
                try await readProviders(credential: credential, directory: neutral) { readings.append(folder.claudeStatus(for: $0)) }
                let encoder = JSONEncoder()
                encoder.dateEncodingStrategy = .millisecondsSince1970
                let data = try encoder.encode(readings.sorted { $0.provider.rawValue < $1.provider.rawValue })
                FileHandle.standardOutput.write(data)
                FileHandle.standardOutput.write(Data([0x0A]))
            } else {
                try await serve(folder: folder, credential: credential, directory: neutral, path: exchange.path)
            }
        } catch {
            FileHandle.standardError.write(Data("AI Usage reader could not open its private data directory or another reader is running.\n".utf8))
            exit(1)
        }
    }

    private static func readProviders(credential: URL?, directory: URL, receive: (UsageReading) throws -> Void) async throws {
        try await withThrowingTaskGroup(of: UsageReading.self) { group in
            group.addTask {
                guard let credential else {
                    let issue: UsageReading.Issue = ProviderProcess.executable(named: "devin") == nil ? .toolMissing : .signIn
                    return UsageReading(provider: .devin, issue: issue)
                }
                return await collect(.devin) { try await DevinQuota.read(credentialAt: credential, in: directory) }
            }
            group.addTask { await collect(.codex) { try CodexQuota.read(in: directory) } }
            group.addTask { await collect(.copilot) { try CopilotQuota.read(in: directory) } }
            group.addTask { await collect(.claude) { try ClaudeQuota.checkSignIn(in: directory) } }
            group.addTask { await collect(.openRouter) { try await OpenRouterQuota.read() } }
            group.addTask { await collect(.deepSeek) { try await DeepSeekQuota.read() } }
            for try await reading in group { try receive(reading) }
        }
    }

    private static func collect(_ provider: UsageProvider, _ run: () async throws -> [UsageLimit]) async -> UsageReading {
        do { return UsageReading(provider: provider, limits: try await run()) }
        catch let issue as UsageReading.Issue { return UsageReading(provider: provider, issue: issue) }
        catch { return UsageReading(provider: provider, issue: .unavailable) }
    }

    private static func serve(folder: UsageExchange, credential: URL?, directory: URL, path: String) async throws {
        let connection = UUID()
        let observer = try folder.makeObserver()
        let (events, continuation) = AsyncStream.makeStream(of: Void.self, bufferingPolicy: .bufferingNewest(1))
        observer.setEventHandler {
            if observer.data.intersection([.delete, .rename]).isEmpty { continuation.yield() }
            else { continuation.finish() }
        }
        observer.resume()
        defer { observer.cancel() }
        let stopSignals = [SIGINT, SIGTERM].map { number in
            signal(number, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: number)
            source.setEventHandler { continuation.finish() }
            source.resume()
            return source
        }
        defer { stopSignals.forEach { $0.cancel() } }
        try folder.write(UsageSnapshot(connection: connection))
        print("AI Usage reader ready: \(path)")
        var sequence: UInt64 = 0
        var readings: [UsageProvider: UsageReading] = [:]
        var acknowledged: UUID?
        var lastStart: ContinuousClock.Instant?
        let clock = ContinuousClock()
        for await _ in events {
            guard let request = try? folder.readRequest(),
                  request.isCurrent(for: connection), request.nonce != acknowledged else { continue }
            acknowledged = request.nonce
            if let lastStart {
                let next = lastStart.advanced(by: .seconds(UsageFiles.refreshInterval))
                let wait = clock.now.duration(to: next)
                if wait > .zero {
                    guard wait < .seconds(request.expiresAt.timeIntervalSinceNow) else { continue }
                    try await clock.sleep(until: next)
                    guard request.isCurrent(for: connection) else { continue }
                }
            }
            guard (try? folder.readRequest())?.nonce == request.nonce else { continue }
            lastStart = clock.now
            var completed = 0
            try await readProviders(credential: credential, directory: directory) { update in
                if update.provider == .claude, update.issue == .signIn { folder.clearClaudeStatus() }
                readings[update.provider] = update
                completed += 1
                sequence += 1
                try folder.write(UsageSnapshot(connection: connection, sequence: sequence,
                                               acknowledgedRequest: completed == UsageProvider.allCases.count ? request.nonce : nil,
                                               readings: UsageProvider.allCases.compactMap { readings[$0] }))
            }
        }
    }
}

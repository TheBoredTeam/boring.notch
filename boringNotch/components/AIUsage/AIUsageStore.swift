import AppKit
import SwiftUI

private final class ScopedUsageFolder: @unchecked Sendable {
    let exchange: UsageExchange
    private let url: URL

    init(_ url: URL) throws {
        guard url.startAccessingSecurityScopedResource() else { throw CocoaError(.fileReadNoPermission) }
        do { exchange = try UsageExchange(url) }
        catch { url.stopAccessingSecurityScopedResource(); throw error }
        self.url = url
    }

    deinit { url.stopAccessingSecurityScopedResource() }
}

private final class PendingUsageCheck: @unchecked Sendable {
    let request: UsageRequest
    private let folder: ScopedUsageFolder
    private let lock = NSLock()
    private var cancelled = false

    init(connection: UUID, folder: ScopedUsageFolder, includeCodexTokens: Bool) {
        request = UsageRequest(connection: connection, includeCodexTokens: includeCodexTokens)
        self.folder = folder
    }

    func send() -> Bool {
        lock.withLock {
            guard !cancelled else { return false }
            return (try? folder.exchange.write(request)) != nil
        }
    }

    func cancel(revoke: Bool = true) {
        lock.withLock { cancelled = true }
        if revoke { Task.detached { [folder, request] in folder.exchange.revoke(request.nonce) } }
    }
}

@MainActor
final class AIUsageStore: ObservableObject {
    static let shared = AIUsageStore()

    @Published private(set) var snapshot: UsageSnapshot?
    @Published private(set) var isPaired = UserDefaults.standard.data(forKey: "aiUsageBookmark") != nil
    @Published private(set) var isLocked = false
    @Published private(set) var isChecking = false
    @Published private(set) var message: String?
    @Published private(set) var isRecordingQuotaHistory = UserDefaults.standard.bool(forKey: "recordAIQuotaHistory")
    @Published private(set) var quotaHistoryRevision = 0
    @Published private(set) var quotaHistoryMessage: String?

    let quotaHistory = QuotaHistoryStore()

    private var sleeping = false
    private var consumers = Set<UUID>()
    private var codexTokenConsumers = Set<UUID>()
    private var lastRecordedCheck: UUID?
    private var folder: ScopedUsageFolder?
    private var observer: DispatchSourceFileSystemObject?
    private var timer: Task<Void, Never>?
    private var deadline: Task<Void, Never>?
    private var generation = UUID()
    private var revision: UInt64 = 0
    private var lastStart: ContinuousClock.Instant?
    private var pending: PendingUsageCheck?
    private let clock = ContinuousClock()

    private init() {
        let notifications = NSWorkspace.shared.notificationCenter
        notifications.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.setSleeping(true) }
        }
        notifications.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.setSleeping(false) }
        }
    }

    func appear(_ id: UUID) {
        consumers.insert(id)
        resumeIfVisible()
    }

    func disappear(_ id: UUID) {
        consumers.remove(id)
        if consumers.isEmpty { suspend() }
    }

    func codexTokensAppear(_ id: UUID) {
        let wasEmpty = codexTokenConsumers.isEmpty
        codexTokenConsumers.insert(id)
        if wasEmpty { request() }
    }

    func codexTokensDisappear(_ id: UUID) {
        codexTokenConsumers.remove(id)
    }

    func setQuotaHistoryRecording(_ enabled: Bool) {
        guard enabled != isRecordingQuotaHistory else { return }
        isRecordingQuotaHistory = enabled
        UserDefaults.standard.set(enabled, forKey: "recordAIQuotaHistory")
        if enabled { request() }
    }

    func clearQuotaHistory() {
        let now = Date.now
        Task {
            do {
                try await quotaHistory.clear(now: now)
                quotaHistoryMessage = nil
                quotaHistoryRevision += 1
            } catch {
                quotaHistoryMessage = "Couldn’t clear recorded quota history."
            }
        }
    }

    func setLocked(_ locked: Bool) {
        isLocked = locked
        if locked {
            suspend()
            snapshot = nil
        } else {
            resumeIfVisible()
        }
    }

    private func setSleeping(_ value: Bool) {
        sleeping = value
        if value { suspend() }
        else { resumeIfVisible() }
    }

    func pair() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.directoryURL = UsageFiles.directory
        panel.prompt = "Pair Reader"
        panel.message = "Select the Exchange folder created by the Boring Notch AI Usage reader."
        panel.begin { [weak self] result in
            guard result == .OK, let url = panel.url else { return }
            self?.finishPairing(url)
        }
    }

    private func finishPairing(_ url: URL) {
        guard url.standardizedFileURL.path == UsageFiles.directory?.standardizedFileURL.path else {
            message = "Select the Exchange folder, not its parent."
            return
        }
        let scope = url.startAccessingSecurityScopedResource()
        defer { if scope { url.stopAccessingSecurityScopedResource() } }
        do {
            _ = try UsageExchange(url)
        } catch {
            message = "Cannot open the private Exchange folder. Check that the reader is running."
            return
        }
        do {
            let bookmark = try url.bookmarkData(options: .withSecurityScope)
            suspend()
            snapshot = nil
            UserDefaults.standard.set(bookmark, forKey: "aiUsageBookmark")
            isPaired = true
            resumeIfVisible()
        } catch {
            message = "macOS could not save access to the Exchange folder."
        }
    }

    func disconnect() {
        suspend()
        snapshot = nil
        message = nil
        UserDefaults.standard.removeObject(forKey: "aiUsageBookmark")
        isPaired = false
    }

    private func resumeIfVisible() {
        guard !consumers.isEmpty, !isLocked, !sleeping, folder == nil,
              let bookmark = UserDefaults.standard.data(forKey: "aiUsageBookmark") else { return }
        do {
            var stale = false
            let url = try URL(resolvingBookmarkData: bookmark, options: [.withSecurityScope, .withoutUI],
                              relativeTo: nil, bookmarkDataIsStale: &stale)
            let access = try ScopedUsageFolder(url)
            if stale {
                let renewed = try url.bookmarkData(options: .withSecurityScope)
                UserDefaults.standard.set(renewed, forKey: "aiUsageBookmark")
            }
            let observer = try access.exchange.makeObserver()
            folder = access
            message = nil
            let source = generation
            observer.setEventHandler { [weak self] in
                let removed = !observer.data.intersection([.rename, .delete]).isEmpty
                Task { @MainActor in
                    guard let self, self.generation == source else { return }
                    if removed {
                        self.disconnect()
                        self.message = "The reader folder changed. Pair it again in Settings."
                    } else { self.reload() }
                }
            }
            self.observer = observer
            observer.resume()
            reload(requestWhenReady: true)
            timer = Task { [weak self] in
                let interval = Duration.seconds(UsageFiles.refreshInterval)
                while !Task.isCancelled {
                    guard let now = self?.clock.now else { return }
                    let due = self?.lastStart?.advanced(by: interval) ?? now
                    do { try await Task.sleep(until: due > now ? due : now.advanced(by: interval)) } catch { return }
                    self?.request()
                }
            }
        } catch {
            snapshot = nil
            message = "Reader access is unavailable. Pair the folder again in Settings."
        }
    }

    private func suspend() {
        generation = UUID()
        observer?.cancel()
        observer = nil
        timer?.cancel()
        timer = nil
        deadline?.cancel()
        deadline = nil
        pending?.cancel()
        pending = nil
        isChecking = false
        folder = nil
    }

    private func reload(requestWhenReady: Bool = false) {
        guard let folder else { return }
        let source = generation
        revision += 1
        let readRevision = revision
        Task { [weak self] in
            let updated = await Task.detached { try? folder.exchange.readSnapshot() }.value
            guard let self, generation == source, revision == readRevision else { return }
            guard let updated, updated.version == UsageSnapshot.version else {
                if snapshot == nil { message = "Start the local AI Usage reader." }
                return
            }
            let bindingChanged = snapshot?.connection != updated.connection
            if bindingChanged {
                isChecking = false
                // The new reader ignores the old connection's request. Revoking it could race the new check.
                pending?.cancel(revoke: false)
                pending = nil
                lastStart = nil
            } else if let snapshot, updated.sequence < snapshot.sequence { return }
            if updated != snapshot { snapshot = updated }
            recordQuotaHistory(from: updated)
            if let pending, updated.acknowledgedRequest == pending.request.nonce {
                isChecking = false
                self.pending = nil
                deadline?.cancel()
                message = nil
            }
            if requestWhenReady || bindingChanged { request() }
        }
    }

    private func recordQuotaHistory(from snapshot: UsageSnapshot) {
        guard isRecordingQuotaHistory, let check = snapshot.acknowledgedRequest, check != lastRecordedCheck else { return }
        lastRecordedCheck = check
        let readings = snapshot.providerReadings
        Task {
            do {
                if try await quotaHistory.record(readings) { quotaHistoryRevision += 1 }
                quotaHistoryMessage = nil
            } catch {
                quotaHistoryMessage = "Couldn’t save recorded quota history."
            }
        }
    }

    func request() {
        guard !isLocked, !sleeping, !isChecking, let folder, let connection = snapshot?.connection else { return }
        if let lastStart, clock.now - lastStart < .seconds(UsageFiles.refreshInterval) { return }
        lastStart = clock.now
        let check = PendingUsageCheck(connection: connection, folder: folder, includeCodexTokens: !codexTokenConsumers.isEmpty)
        pending = check
        isChecking = true
        message = nil
        let source = generation
        deadline?.cancel()
        deadline = Task { [weak self] in
            let wrote = await Task.detached { check.send() }.value
            guard let self, !Task.isCancelled, generation == source, pending === check else { return }
            if wrote {
                do { try await Task.sleep(for: .seconds(15)) } catch { return }
                guard generation == source, pending === check else { return }
            }
            isChecking = false
            pending = nil
            message = wrote ? "No live reply from the reader." : "Couldn’t send a check to the reader."
        }
    }
}

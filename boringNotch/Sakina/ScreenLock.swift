import AppKit

@MainActor
final class ScreenLock {
    static let shared = ScreenLock()
    private static let settlingTime: Duration = .seconds(1)
    private static let recheckTime: Duration = .seconds(5)

    private(set) var isLocked: Bool
    private var handlers: [(Bool) -> Void] = []
    private var checkTask: Task<Void, Never>?

    private init() {
        isLocked = Self.sessionIsLocked
        let session = DistributedNotificationCenter.default()
        observe(Notification.Name("com.apple.screenIsLocked"), in: session) { $0.received(true) }
        observe(Notification.Name("com.apple.screenIsUnlocked"), in: session) { $0.received(false) }
        let workspace = NSWorkspace.shared.notificationCenter
        observe(NSWorkspace.didActivateApplicationNotification, in: workspace) { $0.checkSoon() }
        observe(NSWorkspace.sessionDidBecomeActiveNotification, in: workspace) { $0.checkSoon() }
        observe(NSWorkspace.screensDidWakeNotification, in: workspace) { $0.checkSoon() }
        checkDuringModals()
        checkSoon()
    }

    func onChange(_ handler: @escaping (Bool) -> Void) {
        handlers.append(handler)
    }

    func update(to locked: Bool) {
        guard locked != isLocked else { return }
        isLocked = locked
        handlers.forEach { $0(locked) }
    }

    private func received(_ locked: Bool) {
        update(to: locked)
        checkSoon()
    }

    private func checkSoon() {
        checkTask?.cancel()
        checkTask = Task { [weak self] in
            try? await Task.sleep(for: Self.settlingTime)
            guard !Task.isCancelled else { return }
            self?.update(to: Self.sessionIsLocked)
            repeat {
                try? await Task.sleep(for: Self.recheckTime)
                guard !Task.isCancelled else { return }
                self?.update(to: Self.sessionIsLocked)
            } while self?.isLocked == true
        }
    }

    private func checkDuringModals() {
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.update(to: Self.sessionIsLocked)
            }
        }
        RunLoop.main.add(timer, forMode: .modalPanel)
    }

    private static var sessionIsLocked: Bool {
        let session = CGSessionCopyCurrentDictionary() as? [String: Any]
        return session?["CGSSessionScreenIsLocked"] as? Bool ?? false
    }

    private func observe(
        _ name: Notification.Name,
        in center: NotificationCenter,
        perform action: @escaping @Sendable @MainActor (ScreenLock) -> Void
    ) {
        center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                action(self)
            }
        }
    }
}

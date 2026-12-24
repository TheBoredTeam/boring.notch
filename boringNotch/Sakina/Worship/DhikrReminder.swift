import AppKit
import Combine
import Defaults
import Observation
import SakinaKit

@MainActor
@Observable
final class DhikrReminder {
    static let shared = DhikrReminder()

    private(set) var current: DhikrStep?

    private static let displayTime: Duration = .seconds(8)
    private static let adhanHeadStart: TimeInterval = 1

    @ObservationIgnored private var schedule = ReminderSchedule()
    @ObservationIgnored private var slot: Date?
    @ObservationIgnored private var timer: DispatchSourceTimer?
    @ObservationIgnored private var hideTask: Task<Void, Never>?
    @ObservationIgnored private var lastShown: DhikrStep?
    @ObservationIgnored private var isAsleep = false
    @ObservationIgnored private var isLocked = false
    @ObservationIgnored private var scheduleObserver: AnyCancellable?

    private init() {}

    func start() {
        guard scheduleObserver == nil else { return }
        observeSystem()
        scheduleObserver = Defaults.publisher(.dhikrReminder)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] change in
                MainActor.assumeIsolated {
                    self?.use(change.newValue)
                }
            }

        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--test-dhikr") {
            Task {
                try? await Task.sleep(for: .seconds(5))
                show()
            }
        }
        #endif
    }

    func didShow(_ phrase: DhikrStep) {
        lastShown = phrase
    }

    func hide() {
        hideTask?.cancel()
        hideTask = nil
        current = nil
    }

    private func observeSystem() {
        let workspace = NSWorkspace.shared.notificationCenter
        observe(NSWorkspace.willSleepNotification, in: workspace) { $0.willSleep() }
        observe(NSWorkspace.didWakeNotification, in: workspace) { $0.didWake() }
        observe(.NSSystemClockDidChange, in: .default) { $0.arm() }
        observe(.NSSystemTimeZoneDidChange, in: .default) {
            TimeZone.ReferenceType.resetSystemTimeZone()
            $0.arm()
        }
        let session = DistributedNotificationCenter.default()
        observe(Notification.Name("com.apple.screenIsLocked"), in: session) { $0.screenLocked() }
        observe(Notification.Name("com.apple.screenIsUnlocked"), in: session) { $0.isLocked = false }
        isLocked = Self.isScreenLocked
    }

    private static var isScreenLocked: Bool {
        let session = CGSessionCopyCurrentDictionary() as? [String: Any]
        return session?["CGSSessionScreenIsLocked"] as? Bool ?? false
    }

    private func observe(
        _ name: Notification.Name,
        in center: NotificationCenter,
        perform action: @escaping @Sendable @MainActor (DhikrReminder) -> Void
    ) {
        center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                action(self)
            }
        }
    }

    private func use(_ newSchedule: ReminderSchedule) {
        schedule = newSchedule
        if !schedule.isOn {
            hide()
        }
        arm()
    }

    private func willSleep() {
        isAsleep = true
        timer?.cancel()
        timer = nil
        hide()
    }

    private func didWake() {
        isAsleep = false
        arm()
    }

    private func screenLocked() {
        isLocked = true
        hide()
    }

    private func arm() {
        timer?.cancel()
        timer = nil
        slot = isAsleep ? nil : schedule.next(after: .now, in: .autoupdatingCurrent)
        guard let slot else { return }
        let delay = slot.timeIntervalSinceNow + Self.adhanHeadStart
        let timer = DispatchSource.makeTimerSource(flags: .strict, queue: .main)
        timer.schedule(wallDeadline: .now() + delay, leeway: .seconds(1))
        timer.setEventHandler { [weak self] in
            MainActor.assumeIsolated {
                self?.slotReached()
            }
        }
        timer.resume()
        self.timer = timer
    }

    private func slotReached() {
        if let slot, (0...PrayerAlertPlanner.wakeTolerance).contains(Date.now.timeIntervalSince(slot)) {
            show()
        }
        arm()
    }

    private func show() {
        guard !isLocked, AdhanController.shared.currentAlert == nil,
              let phrase = AdhkarLibrary.reminderPhrases.filter({ $0 != lastShown }).randomElement()
        else { return }
        current = phrase
        hideTask?.cancel()
        hideTask = Task { [weak self] in
            try? await Task.sleep(for: Self.displayTime)
            guard !Task.isCancelled else { return }
            self?.hide()
        }
    }
}

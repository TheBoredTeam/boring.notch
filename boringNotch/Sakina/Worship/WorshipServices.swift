import AppKit
import Defaults
import Observation
import SakinaKit

@MainActor
@Observable
final class WorshipServices {
    static let shared: WorshipServices = {
        let folder = URL.applicationSupportDirectory.appending(path: "Sakina")
        let file = folder.appending(path: "Worship.store")
        #if DEBUG
        let clock = LaunchClock(
            arguments: ProcessInfo.processInfo.arguments,
            launchedAt: NSRunningApplication.current.launchDate ?? .now,
            timeZone: PrayerConfiguration.current?.timeZone ?? .current
        )
        let debugFile = folder.appending(path: "Worship-now.store")
        let services = WorshipServices(
            store: WorshipStore(url: clock == nil ? file : debugFile), now: { clock?.date(at: .now) ?? .now }
        )
        #else
        let services = WorshipServices(store: WorshipStore(url: file))
        #endif
        services.start()
        return services
    }()

    let store: WorshipStore
    let currentDate: () -> Date
    private(set) var now: Date
    private(set) var configuration: PrayerConfiguration?

    private let currentConfiguration: @MainActor () -> PrayerConfiguration?
    @ObservationIgnored private var changeTask: Task<Void, Never>?
    @ObservationIgnored private var preferencesTask: Task<Void, Never>?

    init(
        store: WorshipStore,
        configuration: @escaping @MainActor () -> PrayerConfiguration? = { PrayerConfiguration.current },
        now: @escaping () -> Date = { .now }
    ) {
        self.store = store
        currentConfiguration = configuration
        currentDate = now
        self.configuration = configuration()
        self.now = now()
    }

    var clock: WorshipClock {
        WorshipClock(scheduler: configuration?.scheduler, timeZone: configuration?.timeZone ?? .current)
    }

    var today: WorshipDay {
        clock.day(at: now)
    }

    var timeText: PrayerTimeText {
        configuration?.timeText
            ?? PrayerTimeText(language: CityCatalog.language, region: .current, timeZone: .current)
    }

    func start() {
        guard changeTask == nil else { return }
        updateAfter(NSWorkspace.didWakeNotification, in: NSWorkspace.shared.notificationCenter)
        updateAfter(.NSSystemClockDidChange, in: .default)
        observeLocation()
        preferencesTask = Task { [weak self] in
            for await _ in Defaults.updates(.prayerPreferences, initial: false) {
                self?.update()
            }
        }
        update()
    }

    func refresh() {
        configuration = currentConfiguration()
        now = currentDate()
    }

    func toggle(_ prayer: SakinaPrayer, on day: WorshipDay) {
        refresh()
        guard clock.isOpen(prayer, on: day, at: now) else { return }
        store.toggle(prayer, on: day)
    }

    func toggle(_ sunnah: SunnahPrayer) {
        refresh()
        store.toggle(sunnah, on: today)
    }

    func toggle(extra id: UUID) {
        refresh()
        store.toggle(extra: id, on: today)
    }

    func addExtra(named name: String) {
        refresh()
        store.addExtra(name: name, on: today)
    }

    func removeExtra(_ id: UUID) {
        refresh()
        store.removeExtra(id, from: today)
    }

    func saveDhikr(_ dhikr: CustomDhikr) {
        refresh()
        store.saveCustomDhikr(dhikr, on: today)
    }

    func removeDhikr(_ id: UUID) {
        refresh()
        store.removeCustomDhikr(id, from: today)
    }

    func moveDhikr(_ id: UUID, by places: Int) {
        refresh()
        store.moveCustomDhikr(id, by: places, on: today)
    }

    func addQuranPage() {
        changeQuranPages { $0.add() }
    }

    func undoQuranPage() {
        changeQuranPages { $0.undo() }
    }

    func countTasbeeh() {
        changeTasbeeh { $0.tap() }
    }

    func resetTasbeeh() {
        changeTasbeeh { $0.reset() }
    }

    func chooseTasbeeh(_ edit: (inout TasbeehChoice) -> Void) {
        refresh()
        let old = TasbeehChoice(savedPhrase: Defaults[.tasbeehPhrase], target: Defaults[.tasbeehTarget])
        var new = old
        edit(&new)
        guard store.chooseTasbeeh(new, over: old, on: today) else { return }
        Defaults[.tasbeehPhrase] = new.phrase
        Defaults[.tasbeehTarget] = new.target
    }

    private func changeTasbeeh(_ change: (inout Tasbeeh) -> Void) {
        refresh()
        store.changeTasbeeh(on: today, target: Defaults[.tasbeehTarget], change)
    }

    private func changeQuranPages(_ change: (inout QuranProgress) -> Void) {
        refresh()
        let day = today
        let before = QuranProgress(
            pagesToday: store.summary(of: day).quranPages, currentPage: Defaults[.quranCurrentPage]
        )
        var after = before
        change(&after)
        guard after != before else { return }
        store.setQuranPages(after.pagesToday, on: day)
        guard store.summary(of: day).quranPages == after.pagesToday else { return }
        Defaults[.quranCurrentPage] = after.currentPage
    }

    private func updateAfter(_ name: Notification.Name, in center: NotificationCenter) {
        center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.update()
            }
        }
    }

    private func observeLocation() {
        withObservationTracking {
            _ = PrayerLocationProvider.shared.revision
        } onChange: { [weak self] in
            Task { @MainActor in
                self?.observeLocation()
                self?.update()
            }
        }
    }

    private func update() {
        refresh()
        changeTask?.cancel()
        let delay = clock.nextChange(after: now).timeIntervalSince(now)
        changeTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(delay), tolerance: .milliseconds(100))
            guard !Task.isCancelled else { return }
            self?.update()
        }
    }
}

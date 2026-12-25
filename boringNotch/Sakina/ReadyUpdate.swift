import Combine
import Sparkle

@MainActor
final class ReadyUpdate: NSObject, ObservableObject, SPUUpdaterDelegate {
    static let shared = ReadyUpdate()

    @Published private(set) var version: String?
    private var install: (() -> Void)?

    func restart() {
        install?()
    }

    func updater(
        _ updater: SPUUpdater,
        willInstallUpdateOnQuit item: SUAppcastItem,
        immediateInstallationBlock immediateInstallHandler: @escaping () -> Void
    ) -> Bool {
        guard !item.isCriticalUpdate else { return false }
        install = immediateInstallHandler
        version = item.displayVersionString
        return true
    }

    func updater(
        _ updater: SPUUpdater,
        didFinishUpdateCycleFor updateCheck: SPUUpdateCheck,
        error: (any Error)?
    ) {
        install = nil
        version = nil
    }
}

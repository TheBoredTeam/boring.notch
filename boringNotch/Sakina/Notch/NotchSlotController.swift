import AppKit
import Combine
import Observation
import SakinaKit
import SwiftUI

@MainActor
@Observable
final class NotchSlotController {
    static let shared = NotchSlotController()

    private static let sharedSpaces = "Main"

    private enum Change {
        case post(NotchRequest)
        case withdraw(NotchActivityID)
        case surroundings
    }

    @ObservationIgnored private var slot = NotchSlot()
    private var fullScreens: Set<String> = []

    @ObservationIgnored private var posted: Set<NotchActivityID> = []
    @ObservationIgnored private var contents: [NotchActivityID: any NotchActivityContent] = [:]
    @ObservationIgnored private var screens: [ObjectIdentifier: NotchScreen] = [:]
    @ObservationIgnored private var modelObservers: [ObjectIdentifier: AnyCancellable] = [:]
    @ObservationIgnored private var fullScreenObserver: AnyCancellable?
    @ObservationIgnored private var changes: [Change] = []
    @ObservationIgnored private var isApplying = false
    @ObservationIgnored private var timer: Task<Void, Never>?

    init() {
        observe(NSWorkspace.didWakeNotification, in: NSWorkspace.shared.notificationCenter)
        observe(.NSSystemClockDidChange, in: .default)
        fullScreenObserver = FullscreenMediaDetector.shared.$fullscreenScreens
            .removeDuplicates()
            .sink { [weak self] fullScreens in
                MainActor.assumeIsolated {
                    self?.use(fullScreens)
                }
            }
    }

    func register(_ content: any NotchActivityContent) {
        contents[content.id] = content
    }

    func content(_ id: NotchActivityID) -> (any NotchActivityContent)? {
        contents[id]
    }

    func post(_ request: NotchRequest) {
        apply(.post(request))
    }

    func withdraw(_ id: NotchActivityID) {
        apply(.withdraw(id))
    }

    func attach(_ vm: BoringViewModel) {
        let model = ObjectIdentifier(vm)
        modelObservers[model] = Publishers.CombineLatest3(vm.$notchState, vm.$hideOnClosed, vm.$screenUUID)
            .sink { [weak self] notchState, hideOnClosed, screenUUID in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.screens[model] = self.screen(
                        of: model, notchState: notchState, hideOnClosed: hideOnClosed, screenUUID: screenUUID
                    )
                    self.apply(.surroundings)
                }
            }
    }

    func detach(_ vm: BoringViewModel) {
        let model = ObjectIdentifier(vm)
        modelObservers[model] = nil
        guard screens.removeValue(forKey: model) != nil else { return }
        apply(.surroundings)
    }

    func changeScreens(_ change: () -> Void) {
        let wasApplying = isApplying
        isApplying = true
        change()
        isApplying = wasApplying
        apply(.surroundings)
    }

    func layout(on screen: NotchScreen) -> NotchSlotLayout {
        access(keyPath: \.slot)
        return slot.layout(on: screen)
    }

    func layout(for vm: BoringViewModel) -> NotchSlotLayout {
        layout(on: screen(
            of: ObjectIdentifier(vm), notchState: vm.notchState, hideOnClosed: vm.hideOnClosed,
            screenUUID: vm.screenUUID
        ))
    }

    private func screen(
        of model: ObjectIdentifier, notchState: NotchState, hideOnClosed: Bool, screenUUID: String?
    ) -> NotchScreen {
        NotchScreen(
            id: screenUUID ?? "\(model)",
            isOpen: notchState == .open,
            isNotchHidden: hideOnClosed,
            isFullScreen: isFullScreen(screenUUID)
        )
    }

    private func isFullScreen(_ screenUUID: String?) -> Bool {
        fullScreens.contains { $0 == screenUUID || $0 == Self.sharedSpaces }
    }

    private func use(_ newFullScreens: Set<String>) {
        guard newFullScreens != fullScreens else { return }
        withAnimation(NotchMotion.animation(.smooth)) {
            fullScreens = newFullScreens
        }
        for (model, screen) in screens {
            screens[model]?.isFullScreen = isFullScreen(screen.id)
        }
        apply(.surroundings)
    }

    private func observe(_ name: Notification.Name, in center: NotificationCenter) {
        center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.apply(.surroundings)
            }
        }
    }

    private func apply(_ change: Change) {
        changes.append(change)
        guard !isApplying else { return }
        isApplying = true
        while !changes.isEmpty {
            pass(changes.removeFirst()).forEach(deliver)
        }
        isApplying = false
        arm()
    }

    private func pass(_ change: Change) -> [NotchEvent] {
        let now = NotchMoment.now
        let before = posted
        var next = slot
        var requestsChange = false
        switch change {
        case .post(let request):
            next.post(request, at: now)
            posted.insert(request.id)
            requestsChange = true
        case .withdraw(let id):
            next.withdraw(id)
            posted.remove(id)
        case .surroundings:
            break
        }
        let events = next.update(screens: Array(screens.values), at: now)
        for case .ended(let id, _) in events {
            posted.remove(id)
        }
        if requestsChange || posted != before {
            withAnimation(NotchMotion.animation(.smooth)) {
                slot = next
                withMutation(keyPath: \.slot) {}
            }
        } else {
            slot = next
        }
        return events
    }

    private func deliver(_ event: NotchEvent) {
        switch event {
        case .shown(let id): contents[id]?.shown()
        case .ended(let id, let reason): contents[id]?.ended(reason)
        }
    }

    private func arm() {
        timer?.cancel()
        timer = nil
        guard let delay = slot.delayUntilNextChange(at: .now) else { return }
        timer = Task { [weak self] in
            try? await Task.sleep(for: .seconds(delay), clock: .suspending)
            guard !Task.isCancelled else { return }
            self?.apply(.surroundings)
        }
    }
}

private extension NotchMoment {
    static var now: NotchMoment {
        NotchMoment(date: .now, awakeTime: ProcessInfo.processInfo.systemUptime)
    }
}

import AppKit
import SwiftUI

struct UsageSettingsVisibility: NSViewRepresentable {
    let changed: (Bool) -> Void

    func makeNSView(context: Context) -> Observer {
        let view = Observer()
        view.changed = changed
        return view
    }

    func updateNSView(_ view: Observer, context: Context) {
        view.changed = changed
    }

    static func dismantleNSView(_ view: Observer, coordinator: ()) {
        view.stop()
    }

    final class Observer: NSView {
        var changed: ((Bool) -> Void)?
        private var observers: [NSObjectProtocol] = []
        private var visible = false

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            removeObservers()
            if let window {
                observers = [NSWindow.didChangeOcclusionStateNotification, NSWindow.didMiniaturizeNotification,
                             NSWindow.didDeminiaturizeNotification, NSWindow.willCloseNotification].map { name in
                    NotificationCenter.default.addObserver(forName: name, object: window, queue: .main) { [weak self] _ in
                        Task { @MainActor in self?.report() }
                    }
                }
            }
            Task { @MainActor [weak self] in self?.report() }
        }

        func stop() {
            removeObservers()
            if visible { changed?(false) }
            changed = nil
        }

        private func removeObservers() {
            observers.forEach(NotificationCenter.default.removeObserver)
            observers.removeAll()
        }

        private func report() {
            let now = window.map { $0.isVisible && !$0.isMiniaturized && $0.occlusionState.contains(.visible) } ?? false
            guard visible != now else { return }
            visible = now
            changed?(now)
        }
    }
}

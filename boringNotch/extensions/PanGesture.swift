//
//  PanGesture.swift
//  boringNotch
//
//  Created by Richard Kunkli on 21/08/2024.
//

import AppKit
import SwiftUI
import Defaults

enum PanDirection {
    case left, right, up, down

    var isHorizontal: Bool { self == .left || self == .right }
    var sign: CGFloat { (self == .right || self == .down) ? 1 : -1 }

    func signed(from translation: CGSize) -> CGFloat { (isHorizontal ? translation.width : translation.height) * sign }
    func signed(deltaX: CGFloat, deltaY: CGFloat) -> CGFloat { (isHorizontal ? deltaX : deltaY) * sign }
}

extension View {
    func panGesture(direction: PanDirection, threshold: CGFloat = 4, action: @escaping (CGFloat, NSEvent.Phase) -> Void) -> some View {
        self
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        let s = direction.signed(from: value.translation)
                        guard s > 0, s.magnitude >= threshold else { return }
                        action(s.magnitude, .changed)
                    }
                    .onEnded { _ in action(0, .ended) }
            )
            .background(ScrollMonitor(direction: direction, threshold: threshold, action: action))
    }
}

private struct ScrollMonitor: NSViewRepresentable {
    let direction: PanDirection
    let threshold: CGFloat
    let action: (CGFloat, NSEvent.Phase) -> Void

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        context.coordinator.installMonitor(on: view)
        return view
    }
    func updateNSView(_ nsView: NSView, context: Context) {}
    static func dismantleNSView(_ nsView: NSView, coordinator: Coordinator) { coordinator.removeMonitor() }

    func makeCoordinator() -> Coordinator {
        Coordinator(direction: direction, threshold: threshold, action: action)
    }

    @MainActor final class Coordinator: NSObject {
        private let direction: PanDirection
        private let threshold: CGFloat
        private let action: (CGFloat, NSEvent.Phase) -> Void
        private var localMonitor: Any?
        private var accumulated: CGFloat = 0
        private var active = false
        private var endTask: Task<Void, Never>?
        private let noiseThreshold: CGFloat = 0.2

        init(direction: PanDirection, threshold: CGFloat, action: @escaping (CGFloat, NSEvent.Phase) -> Void) {
            self.direction = direction
            self.threshold = threshold
            self.action = action
        }

        private func scheduleEndTimeout() {
            // Cancel any existing scheduled end and schedule a new one.
            endTask?.cancel()
            endTask = Task { @MainActor in
                // If no new scroll event arrives within this window, consider the gesture ended.
                try? await Task.sleep(for: .milliseconds(300))
                guard !Task.isCancelled else { return }
                if active {
                    action(accumulated.magnitude, .ended)
                } else {
                    action(0, .ended)
                }
                active = false
                accumulated = 0
            }
        }

        func installMonitor(on view: NSView) {
            removeMonitor()

            // Local monitor for normal in-window scroll events.
            localMonitor = NSEvent.addLocalMonitorForEvents(matching: [.scrollWheel]) { [weak self, weak view] event in
                guard let self = self, event.window === view?.window else { return event }
                self.handleScroll(event)
                return event
            }
        }

        func removeMonitor() {
            if let lm = localMonitor {
                NSEvent.removeMonitor(lm)
                self.localMonitor = nil
            }

            accumulated = 0
            active = false
            endTask?.cancel()
            endTask = nil
        }

        private func handleScroll(_ event: NSEvent) {
            if event.phase == .ended || event.momentumPhase == .ended {
                if active {
                    action(accumulated.magnitude, .ended)
                } else {
                    action(0, .ended)
                }
                active = false
                accumulated = 0
                return
            }

            // Only consider scroll events that are primarily along the configured axis.
            let absDX = abs(event.scrollingDeltaX)
            let absDY = abs(event.scrollingDeltaY)
            // Require the movement along the gesture axis to be at least 1.5x the orthogonal axis.
            let axisDominanceFactor: CGFloat = 1.5
            let isAxisDominant: Bool = direction.isHorizontal ? (absDX >= axisDominanceFactor * absDY) : (absDY >= axisDominanceFactor * absDX)
            guard isAxisDominant else { return }

            // Determine whether to normalize system deltas to device (physical) direction.
            let deviceDirectionMultiplier: CGFloat = Defaults[.normalizeGestureDirection] ? (event.isDirectionInvertedFromDevice ? 1 : -1) : 1

            // Scale non-precise (mouse wheel) scrolling deltas so they feel similar to
            // trackpad gestures.
            let rawDelta = direction.signed(
                deltaX: event.scrollingDeltaX * deviceDirectionMultiplier,
                deltaY: event.scrollingDeltaY * deviceDirectionMultiplier
            )
            let scale: CGFloat = event.hasPreciseScrollingDeltas ? 1 : 8
            let delta = rawDelta * scale

            guard delta.magnitude > noiseThreshold else {
                scheduleEndTimeout()
                return
            }

            if delta > 0 {
                accumulated += delta
            } else {
                accumulated = 0
            }

            if !active && accumulated >= threshold {
                active = true
                action(accumulated, .began)
            } else if active {
                action(accumulated, .changed)
            }
            // Schedule a timeout to end the gesture if no further scroll events arrive.
            scheduleEndTimeout()
        }
    }
}


// MARK: - Tab swipe

/// Two-finger horizontal trackpad swipe on the open notch switches tabs, one tab per swipe.
/// Fingers moving left goes to the next tab (content moves left), like paging in Safari.
/// When the Shelf has enough files to scroll sideways, swipes over the files scroll them;
/// swiping over the header row still switches tabs.
struct TabSwipeMonitor: NSViewRepresentable {
    /// True while horizontal swipes should go to the media controls (skip track) instead.
    var yieldsToMediaGestures: Bool = false

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        context.coordinator.install(on: view)
        return view
    }
    func updateNSView(_ nsView: NSView, context: Context) {
        context.coordinator.yieldsToMediaGestures = yieldsToMediaGestures
    }
    static func dismantleNSView(_ nsView: NSView, coordinator: Coordinator) { coordinator.remove() }
    func makeCoordinator() -> Coordinator { Coordinator() }

    @MainActor final class Coordinator {
        private var monitor: Any?
        var yieldsToMediaGestures = false
        private var accumulated: CGFloat = 0
        private var firedThisGesture = false
        private let triggerDistance: CGFloat = 50
        private let headerHeight: CGFloat = 40
        private let shelfItemsThatFit = 3

        func install(on view: NSView) {
            remove()
            monitor = NSEvent.addLocalMonitorForEvents(matching: [.scrollWheel]) { [weak self, weak view] event in
                guard let self, let window = view?.window, event.window === window else { return event }
                self.handle(event, in: window)
                return event
            }
        }

        func remove() {
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
        }

        private func handle(_ event: NSEvent, in window: NSWindow) {
            // Trackpad gestures only; ignore momentum so one swipe = one tab.
            guard event.hasPreciseScrollingDeltas, event.momentumPhase == [] else { return }

            if event.phase == .began || event.phase == .mayBegin {
                accumulated = 0
                firedThisGesture = false
            }
            if event.phase == .ended || event.phase == .cancelled {
                accumulated = 0
                firedThisGesture = false
                return
            }
            guard !firedThisGesture, !yieldsToMediaGestures else { return }

            let dx = event.scrollingDeltaX, dy = event.scrollingDeltaY
            guard abs(dx) >= 1.5 * abs(dy) else { return }

            let coordinator = BoringViewCoordinator.shared
            if coordinator.currentView == .shelf,
               ShelfStateViewModel.shared.items.count > shelfItemsThatFit {
                let inHeader = NSEvent.mouseLocation.y >= window.frame.maxY - headerHeight
                guard inHeader else { return }
            }

            // Normalize to finger direction: with natural scrolling the delta already follows the fingers.
            let fingerDX = event.isDirectionInvertedFromDevice ? dx : -dx
            accumulated += fingerDX

            if abs(accumulated) >= triggerDistance {
                firedThisGesture = true
                coordinator.selectAdjacentTab(accumulated < 0 ? 1 : -1)
            }
        }
    }
}

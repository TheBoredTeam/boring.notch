//
//  LiveLyricsView.swift
//  boringNotch
//

import SwiftUI

/// Flowing lyrics shown beside the player in the open notch.
struct LiveLyricsView: View {
    @EnvironmentObject var vm: BoringViewModel
    @ObservedObject var musicManager = MusicManager.shared
    @ObservedObject var lyricsService = LyricsService.shared

    var body: some View {
        content
            .mask(edgeFade)
            .contentShape(Rectangle())
            .onHover { hovering in
                vm.isHoveringLyrics = hovering
            }
            .onDisappear {
                vm.isHoveringLyrics = false
            }
    }

    @ViewBuilder
    private var content: some View {
        if lyricsService.isFetchingLyrics {
            InterludeDots(color: .white, isBreathing: false)
                .opacity(0.3)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        } else {
            let timeline = LyricsTimeline(lines: lyricsService.syncedLyrics, breakTimes: lyricsService.breakTimes)
            if timeline.hasLines {
                // A new identity per song resets the scroll position and browsing.
                SyncedLyricsView(timeline: timeline, accent: accent)
                    .id(timeline)
            } else {
                PlainLyricsView(text: lyricsService.currentLyrics)
                    .id(lyricsService.currentLyrics)
            }
        }
    }

    private var edgeFade: some View {
        LinearGradient(
            stops: [
                .init(color: .clear, location: 0),
                .init(color: .black, location: 0.18),
                .init(color: .black, location: 0.82),
                .init(color: .clear, location: 1)
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    /// The album color, adjusted to stay readable on the black notch.
    private var accent: Color {
        // Brightening pure black would divide by zero.
        guard Self.luminance(of: musicManager.avgColor) > 0.01 else { return .white }
        let brightened = NSColor(Color(nsColor: musicManager.avgColor).ensureMinimumBrightness(factor: 0.8))
        // Clamped channels leave saturated blues and reds dim, so mix those toward white.
        let luminance = Self.luminance(of: brightened)
        let minimum: CGFloat = 0.5
        guard luminance < minimum,
              let lifted = brightened.usingColorSpace(.sRGB)?
                  .blended(withFraction: (minimum - luminance) / (1 - luminance), of: .white)
        else {
            return Color(nsColor: brightened)
        }
        return Color(nsColor: lifted)
    }

    private static func luminance(of color: NSColor) -> CGFloat {
        guard let rgb = color.usingColorSpace(.sRGB) else { return 0 }
        return 0.2126 * rgb.redComponent + 0.7152 * rgb.greenComponent + 0.0722 * rgb.blueComponent
    }
}

private struct SyncedLyricsView: View {
    /// Everything the playback position is extrapolated from.
    private struct PlaybackClock: Equatable {
        let isPlaying: Bool
        let elapsedTime: TimeInterval
        let timestampDate: Date
        let playbackRate: Double
        let duration: TimeInterval
    }

    /// Where the active row rests, slightly above the middle.
    private static let anchor = UnitPoint(x: 0.5, y: 0.4)
    /// A line becomes active slightly before it is sung, so the spring settles on time.
    /// It also keeps a clicked line selected when the seek lands a little short.
    private static let lead: TimeInterval = 0.25
    private static let minimumSleep: TimeInterval = 0.02
    private static let browsingTimeout: Duration = .seconds(3)

    let timeline: LyricsTimeline
    let accent: Color
    @ObservedObject var musicManager = MusicManager.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var activeIndex: Int?
    @State private var lastScrollDate: Date?

    init(timeline: LyricsTimeline, accent: Color) {
        self.timeline = timeline
        self.accent = accent
        // Start on the right row so opening the notch does not animate to it.
        let position = MusicManager.shared.estimatedPlaybackPosition() + Self.lead
        _activeIndex = State(initialValue: timeline.activeIndex(at: position))
    }

    /// True while the user is scrolling through the lyrics by hand.
    private var isBrowsing: Bool { lastScrollDate != nil }

    var body: some View {
        GeometryReader { geometry in
            ScrollViewReader { proxy in
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(timeline.rows) { row in
                            rowView(row)
                                .id(row.id)
                        }
                    }
                    // Lets the first and last rows reach the anchor.
                    .padding(.top, geometry.size.height * Self.anchor.y)
                    .padding(.bottom, geometry.size.height * (1 - Self.anchor.y))
                }
                // Momentum events count too, which keeps browsing alive until the scroll settles.
                .background(LyricsScrollMonitor { lastScrollDate = Date() })
                .onAppear {
                    scroll(proxy, animated: false)
                }
                .onChange(of: activeIndex) {
                    if !isBrowsing { scroll(proxy, animated: true) }
                }
                .onChange(of: isBrowsing) {
                    if !isBrowsing { scroll(proxy, animated: true) }
                }
            }
        }
        .task(id: clock) {
            await followPlayback()
        }
        .task(id: lastScrollDate) {
            guard lastScrollDate != nil else { return }
            do {
                try await Task.sleep(for: Self.browsingTimeout)
            } catch {
                return
            }
            lastScrollDate = nil
        }
    }

    private var clock: PlaybackClock {
        PlaybackClock(
            isPlaying: musicManager.isPlaying,
            elapsedTime: musicManager.elapsedTime,
            timestampDate: musicManager.timestampDate,
            playbackRate: musicManager.playbackRate,
            duration: musicManager.songDuration
        )
    }

    /// Sleeps from one row to the next instead of polling.
    private func followPlayback() async {
        while !Task.isCancelled {
            let position = musicManager.estimatedPlaybackPosition() + Self.lead
            activeIndex = timeline.activeIndex(at: position)

            // The estimate stops at the duration, so later rows are never reached.
            guard musicManager.isPlaying, musicManager.playbackRate > 0,
                  let next = timeline.nextChange(after: position),
                  next <= musicManager.songDuration
            else {
                return
            }

            let delay = max((next - position) / musicManager.playbackRate, Self.minimumSleep)
            do {
                try await Task.sleep(for: .seconds(delay))
            } catch {
                return
            }
        }
    }

    private func scroll(_ proxy: ScrollViewProxy, animated: Bool) {
        let animation: Animation? = animated && !reduceMotion
            ? .spring(response: 0.55, dampingFraction: 0.85)
            : nil
        withTransaction(Transaction(animation: animation)) {
            proxy.scrollTo(activeIndex ?? 0, anchor: Self.anchor)
        }
    }

    private func rowView(_ row: LyricsTimeline.Row) -> some View {
        let isActive = row.id == activeIndex
        let distance = abs(row.id - (activeIndex ?? -1))

        return Group {
            switch row.kind {
            case .line(let text):
                LyricLineButton(text: text, color: isActive ? accent : .white, isActive: isActive) {
                    activeIndex = row.id
                    lastScrollDate = nil
                    MusicManager.shared.seek(to: row.start)
                }
            case .interlude:
                InterludeDots(
                    color: isActive ? accent : .white,
                    isBreathing: isActive && musicManager.isPlaying && !reduceMotion
                )
            }
        }
        .scaleEffect(isActive || reduceMotion ? 1 : 0.88, anchor: .leading)
        .opacity(opacity(isActive: isActive, distance: distance))
        .blur(radius: isActive || isBrowsing ? 0 : min(CGFloat(distance) * 0.6, 2.5))
        .animation(reduceMotion ? nil : .spring(response: 0.55, dampingFraction: 0.85), value: activeIndex)
        .animation(reduceMotion ? nil : .smooth, value: isBrowsing)
    }

    private func opacity(isActive: Bool, distance: Int) -> Double {
        if isActive { return 1 }
        if isBrowsing { return 0.65 }
        switch distance {
        case ...1: return 0.45
        case 2: return 0.3
        default: return 0.2
        }
    }
}

/// Reports wheel events over its bounds. Hover state is not reliable enough in the notch window to gate on.
private struct LyricsScrollMonitor: NSViewRepresentable {
    let onScroll: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSView {
        let view = PassthroughView()
        context.coordinator.onScroll = onScroll
        context.coordinator.install(on: view)
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        context.coordinator.onScroll = onScroll
    }

    static func dismantleNSView(_ nsView: NSView, coordinator: Coordinator) {
        coordinator.remove()
    }

    private final class PassthroughView: NSView {
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }

    @MainActor
    final class Coordinator {
        var onScroll: () -> Void = {}
        private var monitor: Any?

        func install(on view: NSView) {
            remove()
            monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self, weak view] event in
                if let view, event.window === view.window,
                   view.bounds.contains(view.convert(event.locationInWindow, from: nil)),
                   abs(event.scrollingDeltaY) > abs(event.scrollingDeltaX) {
                    self?.onScroll()
                }
                return event
            }
        }

        func remove() {
            if let monitor {
                NSEvent.removeMonitor(monitor)
                self.monitor = nil
            }
        }
    }
}

private struct LyricLineButton: View {
    let text: String
    let color: Color
    let isActive: Bool
    let action: () -> Void
    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            Text(verbatim: text)
                .font(.system(size: 17, weight: .bold, design: .rounded))
                .foregroundStyle(color)
                .lineLimit(3)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(
                    RoundedRectangle(cornerRadius: 6)
                        .fill(.white.opacity(isHovering ? 0.12 : 0))
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            isHovering = hovering
        }
        .accessibilityAddTraits(isActive ? .isSelected : [])
    }
}

/// Stands for an instrumental stretch, and for lyrics still loading.
private struct InterludeDots: View {
    let color: Color
    let isBreathing: Bool

    var body: some View {
        Group {
            // The animator is only in the tree while breathing, so nothing keeps animating otherwise.
            if isBreathing {
                PhaseAnimator([false, true]) { isExpanded in
                    dots
                        .scaleEffect(isExpanded ? 1 : 0.75, anchor: .leading)
                        .opacity(isExpanded ? 1 : 0.5)
                } animation: { _ in
                    .easeInOut(duration: 1.1)
                }
            } else {
                dots
            }
        }
        .frame(height: 22)
        .padding(.horizontal, 6)
        .accessibilityHidden(true)
    }

    private var dots: some View {
        HStack(spacing: 5) {
            ForEach(0..<3, id: \.self) { _ in
                Circle()
                    .fill(color)
                    .frame(width: 7, height: 7)
            }
        }
    }
}

private struct PlainLyricsView: View {
    let text: String

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            Text(verbatim: text)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.white.opacity(0.75))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 6)
                // Keeps the first and last lines clear of the edge fade.
                .padding(.vertical, 24)
        }
    }
}

//
//  LiveLyricsComponents.swift
//  boringNotch
//

import SwiftUI

@MainActor
enum LyricsFont {
    static let synced: NSFont = {
        let base = NSFont.systemFont(ofSize: 16, weight: .regular)
        return base.fontDescriptor.withDesign(.rounded).flatMap { NSFont(descriptor: $0, size: 16) } ?? base
    }()
    static let plain = NSFont.systemFont(ofSize: 13, weight: .regular)

    static func width(of text: String, font: NSFont) -> CGFloat {
        ceil((text as NSString).size(withAttributes: [.font: font]).width) + 1
    }
}

/// A line that fills with white as it is sung, or is white throughout without word times.
struct KaraokeLine: View {
    /// Width of the soft edge of the fill, about one letter.
    private static let softness: CGFloat = 10

    let text: String
    let start: Double
    let gap: Double?
    let sungLength: Double?
    let words: [Lyricsfile.Word]
    let width: CGFloat
    let clock: PlaybackClock

    @Environment(\.isOutgoingLyric) private var isOutgoing
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isFilled = false

    /// Word times and positions. Worked out in `body`, which SwiftUI only
    /// reruns when an input changes, rather than on every parent update.
    private struct Layout {
        let timing: LyricsWordTiming
        let textWidth: CGFloat
        let spans: [ClosedRange<CGFloat>]
        let isRightToLeft: Bool
    }

    private var hasWordTimes: Bool { !words.isEmpty }

    private var timing: LyricsWordTiming {
        LyricsWordTiming(text: text, words: words, lineStart: start, gap: gap)
            ?? LyricsWordTiming(text: text, gap: gap, sungLength: sungLength)
    }

    private var layout: Layout {
        let timing = timing
        let textWidth = LyricsFont.width(of: text, font: LyricsFont.synced)
        func prefixWidth(to index: String.Index) -> CGFloat {
            min(LyricsFont.width(of: String(text[..<index]), font: LyricsFont.synced), textWidth)
        }
        let spans = timing.words.map { word in
            let lower = prefixWidth(to: word.range.lowerBound)
            let upper = word.range.upperBound == text.endIndex ? textWidth : prefixWidth(to: word.range.upperBound)
            return lower...max(lower, upper)
        }
        // Hebrew and Arabic scripts fill from the right.
        let isRightToLeft = text.unicodeScalars.first { $0.properties.isAlphabetic }
            .map { (0x0590...0x08FF).contains($0.value) } ?? false
        return Layout(timing: timing, textWidth: textWidth, spans: spans, isRightToLeft: isRightToLeft)
    }

    var body: some View {
        let layout = layout
        let isStill = !hasWordTimes && layout.textWidth <= width

        TimelineView(.animation(paused: !clock.isPlaying || isFilled || isStill)) { context in
            line(layout, elapsed: elapsed(at: context.date, timing: layout.timing))
        }
        .task(id: clock) {
            await stopTickingWhenFilled()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: text))
    }

    /// Time into the line as the fill sees it.
    private func fillTime(at date: Date = Date()) -> Double {
        MusicManager.shared.estimatedPlaybackPosition(at: date) - start
    }

    private func elapsed(at date: Date, timing: LyricsWordTiming) -> Double {
        if isFilled { return timing.duration }
        let time = fillTime(at: date)
        // A line on its way out finishes its last word, but does not empty after a seek back.
        return time < 0 && isOutgoing ? timing.duration : max(time, 0)
    }

    private func stopTickingWhenFilled() async {
        isFilled = false
        guard clock.isPlaying, clock.playbackRate > 0 else { return }
        let remaining = timing.duration - fillTime()
        do {
            try await Task.sleep(for: .seconds(max(remaining, 0) / clock.playbackRate))
        } catch {
            return
        }
        isFilled = true
    }

    private func line(_ layout: Layout, elapsed: Double) -> some View {
        let textWidth = layout.textWidth
        let isRightToLeft = layout.isRightToLeft
        let edge = layout.timing.fillEdge(at: elapsed, spans: layout.spans)
        let scrolled = LyricsScroll.offset(
            edge: edge, textWidth: textWidth, stripWidth: width, isStepped: reduceMotion
        )
        // Right-to-left lines start with their right end in view.
        let x = isRightToLeft ? scrolled - max(textWidth - width, 0) : -scrolled
        // Stretched so the soft edge is fully outside the text at both ends.
        let front = edge * (textWidth + Self.softness) / textWidth

        return label(width: textWidth, opacity: hasWordTimes ? 0.35 : 1)
            .overlay {
                if hasWordTimes {
                    label(width: textWidth, opacity: 1)
                        .mask(
                            LinearGradient(
                                colors: [.black, .clear],
                                startPoint: UnitPoint(x: (front - Self.softness) / textWidth, y: 0.5),
                                endPoint: UnitPoint(x: front / textWidth, y: 0.5)
                            )
                            .scaleEffect(x: isRightToLeft ? -1 : 1)
                        )
                }
            }
            .offset(x: x)
            .frame(width: width, height: LiveLyricsView.height, alignment: .leading)
            .lyricsEdgeFade(hiddenLeading: -x, hiddenTrailing: textWidth + x - width)
    }

    private func label(width: CGFloat, opacity: Double) -> some View {
        Text(verbatim: text)
            .font(Font(LyricsFont.synced))
            .foregroundStyle(.white.opacity(opacity))
            .lineLimit(1)
            .fixedSize()
            .frame(width: width, alignment: .leading)
    }
}

extension View {
    /// Fades the sides where text is hidden, growing with the hidden amount so nothing pops.
    fileprivate func lyricsEdgeFade(hiddenLeading: CGFloat, hiddenTrailing: CGFloat) -> some View {
        // Room around the line, so a blur applied later is not cut off.
        let room: CGFloat = 8
        let leading = min(max(hiddenLeading / 16, 0), 1)
        let trailing = min(max(hiddenTrailing / LyricsScroll.trailingFade, 0), 1)

        return padding(room)
            .mask(
                HStack(spacing: 0) {
                    Color.black.opacity(1 - leading)
                        .frame(width: room)
                    LinearGradient(
                        colors: [.black.opacity(1 - leading), .black], startPoint: .leading, endPoint: .trailing
                    )
                    .frame(width: 16)
                    Color.black
                    LinearGradient(
                        colors: [.black, .black.opacity(1 - trailing)], startPoint: .leading, endPoint: .trailing
                    )
                    .frame(width: LyricsScroll.trailingFade)
                    Color.black.opacity(1 - trailing)
                        .frame(width: room)
                }
            )
            .padding(-room)
    }
}

/// Lines change in place, going soft as they fade.
struct LyricsBlurTransition: Transition {
    let isBlurred: Bool

    func body(content: Content, phase: TransitionPhase) -> some View {
        content
            .environment(\.isOutgoingLyric, phase == .didDisappear)
            .blur(radius: isBlurred ? radius(in: phase) : 0)
            .opacity(phase.isIdentity ? 1 : 0)
    }

    /// The old line dissolves further than the new one starts out.
    private func radius(in phase: TransitionPhase) -> CGFloat {
        switch phase {
        case .willAppear: 8
        case .identity: 0
        case .didDisappear: 16
        }
    }
}

private struct IsOutgoingLyricKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    fileprivate(set) var isOutgoingLyric: Bool {
        get { self[IsOutgoingLyricKey.self] }
        set { self[IsOutgoingLyricKey.self] = newValue }
    }
}

/// Untimed lyrics as one long row that only moves when scrolled.
struct PlainLyricsStrip: View {
    private let text: String
    private let width: CGFloat
    private let textWidth: CGFloat
    @EnvironmentObject var vm: BoringViewModel
    @State private var position: CGFloat = 0

    init(text: String, width: CGFloat) {
        let joined = text
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
        self.text = joined
        self.width = width
        textWidth = LyricsFont.width(of: joined, font: LyricsFont.plain)
    }

    var body: some View {
        Text(verbatim: text)
            .font(Font(LyricsFont.plain))
            .foregroundStyle(.white.opacity(0.75))
            .lineLimit(1)
            .fixedSize()
            .offset(x: -position)
            .frame(width: width, height: LiveLyricsView.height, alignment: .leading)
            .lyricsEdgeFade(hiddenLeading: position, hiddenTrailing: textWidth - position - width)
            .contentShape(Rectangle())
            .background(LyricsScrollMonitor { delta in
                position = min(max(position - delta, 0), max(textWidth - width, 0))
            })
            .onHover { hovering in
                vm.isHoveringLyrics = hovering
            }
            .onDisappear {
                vm.isHoveringLyrics = false
            }
    }
}

/// Reports wheel travel over its bounds, from either axis, as horizontal points.
struct LyricsScrollMonitor: NSViewRepresentable {
    let onScroll: (CGFloat) -> Void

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
        /// A notched mouse wheel reports lines rather than points.
        private static let pointsPerLine: CGFloat = 10

        var onScroll: (CGFloat) -> Void = { _ in }
        private var monitor: Any?

        func install(on view: NSView) {
            remove()
            monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self, weak view] event in
                if let view, event.window === view.window,
                   view.bounds.contains(view.convert(event.locationInWindow, from: nil)) {
                    let isHorizontal = abs(event.scrollingDeltaX) > abs(event.scrollingDeltaY)
                    let delta = isHorizontal ? event.scrollingDeltaX : event.scrollingDeltaY
                    if delta != 0 {
                        self?.onScroll(event.hasPreciseScrollingDeltas ? delta : delta * Self.pointsPerLine)
                    }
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

/// Stands for an instrumental stretch, and for lyrics still loading.
struct LyricsDots: View {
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
        .accessibilityHidden(true)
    }

    private var dots: some View {
        HStack(spacing: 5) {
            ForEach(0..<3, id: \.self) { _ in
                Circle()
                    .fill(.white)
                    .frame(width: 6, height: 6)
            }
        }
    }
}

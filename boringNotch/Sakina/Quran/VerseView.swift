import AppKit
import SakinaKit
import SwiftUI

struct VerseView: View {
    private let timeline: VerseTimeline
    private let surah: Int
    private let size: CGFloat
    private let color: Color
    private let alignment: TextAlignment
    private let showsSurahName: Bool
    private let scrollsByLine: Bool
    private let place: (Date) -> TimeInterval
    private let isPlaying: Bool
    private let rate: Double
    private let jump: Int
    private let onLineChange: (VerseTimeline.Line) -> Void
    private let onScrollAreaHover: (Bool) -> Void

    init(
        timeline: VerseTimeline, surah: Int, size: CGFloat, color: Color = .white, alignment: TextAlignment = .center,
        showsSurahName: Bool = true, scrollsByLine: Bool = false, place: @escaping (Date) -> TimeInterval,
        isPlaying: Bool, rate: Double = 1, jump: Int, onLineChange: @escaping (VerseTimeline.Line) -> Void = { _ in },
        onScrollAreaHover: @escaping (Bool) -> Void = { _ in }
    ) {
        self.timeline = timeline
        self.surah = surah
        self.size = size
        self.color = color
        self.alignment = alignment
        self.showsSurahName = showsSurahName
        self.scrollsByLine = scrollsByLine
        self.place = place
        self.isPlaying = isPlaying
        self.rate = rate
        self.jump = jump
        self.onLineChange = onLineChange
        self.onScrollAreaHover = onScrollAreaHover
    }

    var body: some View {
        LineFollower(
            lines: timeline, place: place, isPlaying: isPlaying, rate: rate, jump: jump,
            nextChange: timeline.nextChange
        ) { now in
            let line = timeline.line(at: now)
            ZStack {
                if let text = timeline.text(of: line, surah: surah, in: .bundled) {
                    VerseText(
                        text: text, size: size, color: color, alignment: alignment, scrollsByLine: scrollsByLine,
                        timeline: timeline, place: place, isPlaying: isPlaying, rate: rate, jump: jump,
                        takeStart: timeline.time(ofProgress: 0, at: now), onScrollAreaHover: onScrollAreaHover
                    )
                    .id(text)
                } else if showsSurahName {
                    SurahTitle(surah: surah, size: size)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .onChange(of: line, initial: true) { onLineChange(line) }
        }
    }
}

struct SurahTitle: View {
    let surah: Int
    let size: CGFloat

    var body: some View {
        Text(QuranPages.surahNames[surah - 1].text(in: CityCatalog.language))
            .font(.system(size: size, weight: .semibold))
            .foregroundStyle(Color.prayerGold)
            .lineLimit(1)
    }
}

private struct VerseText: View {
    private struct Follow: Equatable {
        let isPlaying, isScrollable: Bool
        let rate: Double
        let jump: Int
        let takeStart: TimeInterval
    }

    private static let indicatorWidth: CGFloat = 12
    private static let edge: CGFloat = 2.5
    private static let scrollingLineSpacing: CGFloat = 4

    let text: String
    let size: CGFloat
    let color: Color
    let alignment: TextAlignment
    let scrollsByLine: Bool
    let timeline: VerseTimeline
    let place: (Date) -> TimeInterval
    let isPlaying: Bool
    let rate: Double
    let jump: Int
    let takeStart: TimeInterval
    let onScrollAreaHover: (Bool) -> Void

    @State private var scroller = VerseScroller()
    @State private var isScrollable = false

    var body: some View {
        Color.clear
            .accessibilityElement()
            .accessibilityLabel(text)
            .accessibilityAddTraits(.isStaticText)
            .overlay {
                ViewThatFits(in: .vertical) {
                    ForEach([8, 4, 0], id: \.self) { lineSpacing in
                        verse(size: size, lineSpacing: lineSpacing)
                            .padding(.vertical, lineSpacing / 2)
                    }
                    ScrollArea(
                        scrollsByDragging: true, fadesTop: !scrollsByLine, fadesBottom: false,
                        onOverflowChange: { isScrollable = $0 }
                    ) {
                        verse(size: scrollingSize, lineSpacing: Self.scrollingLineSpacing)
                            .padding(.horizontal, alignment == .center ? Self.indicatorWidth : 0)
                            .padding(.vertical, Self.edge)
                            .background(VerseScroller.Anchor(scroller: scroller))
                    }
                    .scrollIndicators(alignment == .center ? .automatic : .hidden)
                }
                .accessibilityHidden(true)
            }
            .onScrollAreaHover(whileScrollable: isScrollable, onScrollAreaHover)
            .task(id: Follow(
                isPlaying: isPlaying, isScrollable: isScrollable, rate: rate, jump: jump, takeStart: takeStart
            )) {
                await follow()
            }
    }

    private var scrollingSize: CGFloat { size - 2 }

    private func verse(size: CGFloat, lineSpacing: CGFloat) -> some View {
        Text(text)
            .font(.dhikr(size: size))
            .lineSpacing(lineSpacing)
            .foregroundStyle(color)
            .multilineTextAlignment(alignment)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: alignment == .leading ? .leading : .center)
            .environment(\.layoutDirection, .rightToLeft)
    }

    private func follow() async {
        guard isScrollable else { return }
        let font = NSFont.dhikr(size: scrollingSize)
        let line = NSLayoutManager().defaultLineHeight(for: font) + Self.scrollingLineSpacing
        while !Task.isCancelled {
            let now = place(.now)
            let step = scrollsByLine || NotchMotion.isReduced ? line : nil
            guard let next = scroller.follow(timeline.progress(at: now), by: step), isPlaying else { return }
            let wait = (timeline.time(ofProgress: next, at: now) - now) / rate
            try? await Task.sleep(for: .seconds(max(wait, 1 / 60)))
        }
    }
}

@MainActor
private final class VerseScroller {
    struct Anchor: NSViewRepresentable {
        let scroller: VerseScroller

        func makeNSView(context: Context) -> NSView {
            let view = NSView()
            scroller.anchor = view
            return view
        }

        func updateNSView(_ nsView: NSView, context: Context) {}
    }

    private static let arrival = 0.9

    private weak var anchor: NSView?
    private var lastOffset: CGFloat?
    private var isMovedByHand = false

    func follow(_ progress: Double, by line: CGFloat?) -> Double? {
        guard let scrollView = anchor?.enclosingScrollView, let document = scrollView.documentView else { return nil }
        let clip = scrollView.contentView
        if let lastOffset, abs(clip.bounds.minY - lastOffset) > 0.1 { isMovedByHand = true }
        let end = document.frame.height - clip.bounds.height
        guard !isMovedByHand, end > 0 else { return nil }
        let step = line ?? 1 / (scrollView.window?.backingScaleFactor ?? 2)
        let steps = (min(progress / Self.arrival, 1) * end / step).rounded(.down)
        let hasArrived = progress >= Self.arrival
        clip.scroll(to: NSPoint(x: clip.bounds.minX, y: hasArrived ? end : steps * step))
        scrollView.reflectScrolledClipView(clip)
        lastOffset = clip.bounds.minY
        return hasArrived ? nil : min((steps + 1) * step / end, 1) * Self.arrival
    }
}

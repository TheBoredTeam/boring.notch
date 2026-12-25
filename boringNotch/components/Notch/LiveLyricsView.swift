//
//  LiveLyricsView.swift
//  boringNotch
//

import SwiftUI

/// One row of lyrics under the artist name, sliding along with playback.
struct LiveLyricsView: View {
    static let height: CGFloat = 20
    /// Room left of the text for the fade, so the first letter stays aligned and undimmed.
    static let leadingInset: CGFloat = 6

    /// Width of the song title column, which the sung line lines up with.
    let width: CGFloat
    @EnvironmentObject var vm: BoringViewModel
    @ObservedObject var musicManager = MusicManager.shared
    @ObservedObject var lyricsService = LyricsService.shared

    var body: some View {
        content
            .frame(width: width + Self.leadingInset, height: Self.height, alignment: .leading)
            .mask(edgeFade)
            .clipped()
            .contentShape(Rectangle())
            .onHover { hovering in
                vm.isHoveringLyrics = hovering
            }
            .onDisappear {
                vm.isHoveringLyrics = false
            }
            .padding(.leading, -Self.leadingInset)
    }

    @ViewBuilder
    private var content: some View {
        if lyricsService.isFetchingLyrics {
            LyricsDots(color: .white, isBreathing: false)
                .opacity(0.3)
                .padding(.leading, Self.leadingInset)
        } else {
            let timeline = LyricsTimeline(lines: lyricsService.syncedLyrics, breakTimes: lyricsService.breakTimes)
            if timeline.hasLines {
                // A new identity per song resets the position and browsing.
                SyncedLyricsStrip(timeline: timeline, width: width, accent: accent)
                    .id(timeline)
            } else {
                PlainLyricsStrip(text: lyricsService.currentLyrics, width: width)
                    .id(lyricsService.currentLyrics)
            }
        }
    }

    private var edgeFade: some View {
        HStack(spacing: 0) {
            LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing)
                .frame(width: Self.leadingInset)
            Color.black
            LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing)
                .frame(width: LyricsPan.trailingFade)
        }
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

private struct SyncedLyricsStrip: View {
    /// Everything the playback position is extrapolated from.
    private struct PlaybackClock: Equatable {
        let isPlaying: Bool
        let elapsedTime: TimeInterval
        let timestampDate: Date
        let playbackRate: Double
        let duration: TimeInterval
    }

    private struct PanKey: Equatable {
        let activeIndex: Int?
        let clock: PlaybackClock
        let isBrowsing: Bool
        let width: CGFloat
    }

    /// A line becomes active slightly before it is sung, so the spring settles on time.
    /// It also keeps a clicked line selected when the seek lands a little short.
    private static let lead: TimeInterval = 0.25
    private static let minimumSleep: TimeInterval = 0.02
    private static let browsingTimeout: Duration = .seconds(3)
    private static let slide = Animation.spring(response: 0.55, dampingFraction: 0.85)
    private static let spacing: CGFloat = 14
    private static let itemPadding: CGFloat = 4

    let timeline: LyricsTimeline
    let width: CGFloat
    let accent: Color
    /// Text widths and leading edges of the items, measured up front so both slides are exact.
    private let textWidths: [CGFloat]
    private let positions: [CGFloat]

    @ObservedObject var musicManager = MusicManager.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var activeIndex: Int?
    @State private var lastScrollDate: Date?
    /// Position of the row while the user scrolls it by hand, nil while it follows playback.
    @State private var browsedPosition: CGFloat?
    /// Extra travel through a line that is longer than the strip.
    @State private var pan: CGFloat = 0
    @State private var panAnimation: Animation?
    @State private var pannedIndex: Int?
    /// When the current linear run is over.
    @State private var panEndDate = Date.distantPast
    /// Replacing the row is the one dependable way to stop a running linear animation.
    @State private var panGeneration = 0

    init(timeline: LyricsTimeline, width: CGFloat, accent: Color) {
        self.timeline = timeline
        self.width = width
        self.accent = accent

        let textWidths = timeline.rows.map { row -> CGFloat in
            switch row.kind {
            case .line(let text): LyricsFont.width(of: text, font: LyricsFont.synced)
            case .interlude: LyricsDots.width
            }
        }
        var positions: [CGFloat] = []
        var x: CGFloat = 0
        for textWidth in textWidths {
            positions.append(x)
            x += textWidth + 2 * Self.itemPadding + Self.spacing
        }
        self.textWidths = textWidths
        self.positions = positions

        // Start on the right line so opening the notch does not animate to it.
        let position = MusicManager.shared.estimatedPlaybackPosition() + Self.lead
        _activeIndex = State(initialValue: timeline.activeIndex(at: position))
    }

    private var isBrowsing: Bool { browsedPosition != nil }

    private var restingPosition: CGFloat { positions[activeIndex ?? 0] }

    var body: some View {
        let position = browsedPosition ?? restingPosition

        HStack(spacing: Self.spacing) {
            ForEach(timeline.rows) { row in
                item(row, rowPosition: position + pan)
            }
        }
        // Text, not the hover padding around it, lines up with the title.
        .offset(x: LiveLyricsView.leadingInset - Self.itemPadding - position)
        .animation(reduceMotion || isBrowsing ? nil : Self.slide, value: position)
        .offset(x: -pan)
        .animation(panAnimation, value: pan)
        .id(panGeneration)
        .transition(.identity)
        .frame(width: width + LiveLyricsView.leadingInset, alignment: .leading)
        .background(LyricsScrollMonitor(onScroll: browse))
        .task(id: clock) {
            await followPlayback()
        }
        .task(id: PanKey(activeIndex: activeIndex, clock: clock, isBrowsing: isBrowsing, width: width)) {
            await panActiveLine()
        }
        .task(id: lastScrollDate) {
            guard lastScrollDate != nil else { return }
            do {
                try await Task.sleep(for: Self.browsingTimeout)
            } catch {
                return
            }
            endBrowsing()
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

    private var playbackPosition: TimeInterval {
        musicManager.estimatedPlaybackPosition() + Self.lead
    }

    /// Sleeps from one row to the next instead of polling.
    private func followPlayback() async {
        while !Task.isCancelled {
            let position = playbackPosition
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

    private func activePan() -> LyricsPan? {
        guard !reduceMotion, let index = activeIndex else { return nil }
        let row = timeline.rows[index]
        return LyricsPan(textWidth: textWidths[index], stripWidth: width, start: row.start, end: row.end)
    }

    /// Puts a long line where the elapsed time says it should be, then lets it run to its end.
    private func panActiveLine() async {
        guard !isBrowsing else { return }
        let isSameLine = pannedIndex == activeIndex
        // The first placement and corrections within a line jump, a new line slides.
        panAnimation = isSameLine || pannedIndex == nil || reduceMotion ? nil : Self.slide
        stopRunningPan()
        pannedIndex = activeIndex

        guard let plan = activePan(), let index = activeIndex else {
            pan = 0
            return
        }
        let elapsed = playbackPosition - timeline.rows[index].start
        pan = plan.offset(at: elapsed)

        let rate = musicManager.playbackRate
        guard musicManager.isPlaying, rate > 0, elapsed < plan.finish else { return }

        // Even without a hold, the jump above has to be drawn before the linear run starts.
        let wait = max((plan.hold - elapsed) / rate, Self.minimumSleep)
        do {
            try await Task.sleep(for: .seconds(wait))
        } catch {
            return
        }
        let resumed = max(playbackPosition - timeline.rows[index].start, plan.hold)
        let duration = max(plan.finish - resumed, 0) / rate
        panAnimation = .linear(duration: duration)
        pan = plan.distance
        panEndDate = Date().addingTimeInterval(duration)
    }

    private func stopRunningPan() {
        guard Date() < panEndDate else { return }
        panGeneration += 1
        panEndDate = .distantPast
    }

    private func browse(by delta: CGFloat) {
        if browsedPosition == nil {
            var panned: CGFloat = 0
            if let plan = activePan(), let index = activeIndex {
                panned = plan.offset(at: playbackPosition - timeline.rows[index].start)
            }
            browsedPosition = restingPosition + panned
            panAnimation = nil
            pan = 0
            stopRunningPan()
        }

        // Far enough to bring the end of the last line into view.
        let lastWidth = textWidths.last ?? 0
        let end = (positions.last ?? 0) + max(lastWidth - width + LyricsPan.trailingFade, 0)
        browsedPosition = min(max((browsedPosition ?? 0) - delta, 0), end)
        lastScrollDate = Date()
    }

    private func endBrowsing() {
        lastScrollDate = nil
        browsedPosition = nil
        // Lets the pan task treat the active line as newly arrived.
        pannedIndex = -1
    }

    private func item(_ row: LyricsTimeline.Row, rowPosition: CGFloat) -> some View {
        let isActive = row.id == activeIndex
        let distance = abs(row.id - (activeIndex ?? -1))
        let itemWidth = textWidths[row.id] + 2 * Self.itemPadding
        // Clipping does not limit clicks, so only the part inside the strip accepts them.
        let left = positions[row.id] - rowPosition + LiveLyricsView.leadingInset - Self.itemPadding
        let hitStart = max(-left, 0)
        let hitWidth = max(min(itemWidth, width + LiveLyricsView.leadingInset - left) - hitStart, 0)

        return Group {
            switch row.kind {
            case .line(let text):
                LyricLineButton(
                    text: text,
                    color: isActive ? accent : .white,
                    isActive: isActive,
                    hitArea: CGRect(x: hitStart, y: 0, width: hitWidth, height: LiveLyricsView.height)
                ) {
                    activeIndex = row.id
                    endBrowsing()
                    MusicManager.shared.seek(to: row.start)
                }
            case .interlude:
                LyricsDots(
                    color: isActive ? accent : .white,
                    isBreathing: isActive && musicManager.isPlaying && !reduceMotion
                )
                // Scrolled past the strip they would lie over the album art.
                .allowsHitTesting(false)
            }
        }
        .frame(width: itemWidth, height: LiveLyricsView.height, alignment: .leading)
        .scaleEffect(isActive ? 1 : 0.92, anchor: .leading)
        .opacity(opacity(isActive: isActive, distance: distance))
        // Rows further out are outside the strip, so they are not worth blurring.
        .blur(radius: isActive || isBrowsing || distance > 4 ? 0 : min(CGFloat(distance) * 0.6, 2.5))
        .animation(reduceMotion ? nil : Self.slide, value: activeIndex)
        .animation(reduceMotion ? nil : .smooth, value: isBrowsing)
    }

    private func opacity(isActive: Bool, distance: Int) -> Double {
        if isActive { return 1 }
        if isBrowsing { return 0.65 }
        switch distance {
        case ...1: return 0.4
        case 2: return 0.3
        default: return 0.2
        }
    }
}

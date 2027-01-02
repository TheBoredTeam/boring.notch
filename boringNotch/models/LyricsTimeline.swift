//
//  LyricsTimeline.swift
//  boringNotch
//

import Foundation

/// Time-ordered rows of a synced song: sung lines and the instrumental breaks between them.
struct LyricsTimeline: Hashable {
    enum Kind: Hashable {
        case line(String)
        case interlude
    }

    struct Row: Hashable, Identifiable {
        /// Position in `rows`.
        let id: Int
        let kind: Kind
        let start: Double
        /// Start of the following row, nil for the last one.
        let end: Double?
        /// When a line stops being sung, nil unless word times or a break marker say so.
        let sungEnd: Double?
        /// Word times, empty when LRCLIB has none that fit the line.
        let words: [Lyricsfile.Word]
        /// Playback position at which the row takes over, a little before `start`.
        let showsAt: Double
    }

    /// Shorter instrumental stretches are not worth a row of their own.
    private static let minimumBreak: Double = 5
    /// Without a break marker, only a gap this long is assumed to be instrumental.
    private static let estimatedBreakGap: Double = 12
    /// LRC has no line end times, so this is a guess at how long a line is sung.
    private static let estimatedLineLength: Double = 6

    let rows: [Row]

    var hasLines: Bool { !rows.isEmpty }

    private struct Entry {
        let kind: Kind
        let start: Double
        var sungEnd: Double?
        var words: [Lyricsfile.Word] = []
    }

    /// Both inputs must be sorted by time.
    init(lines: [(time: Double, text: String)], breakTimes: [Double]) {
        self.init(timedLines: lines.map { ($0.time, $0.text, []) }, breakTimes: breakTimes)
    }

    init(lines: [Lyricsfile.Line]) {
        let sorted = lines.sorted { $0.start < $1.start }
        self.init(timedLines: sorted.map { ($0.start, $0.text, $0.words) }, breakTimes: [])
    }

    /// Lines made only of notes, or of nothing, count as break markers.
    private init(timedLines: [(time: Double, text: String, words: [Lyricsfile.Word])], breakTimes: [Double]) {
        let sung = timedLines.filter { !Self.isBreakMarker($0.text) }
        let markers = (breakTimes + timedLines.filter { Self.isBreakMarker($0.text) }.map(\.time)).sorted()

        var entries: [Entry] = []
        if let first = sung.first, first.time >= Self.minimumBreak {
            entries.append(Entry(kind: .interlude, start: 0))
        }

        for (index, line) in sung.enumerated() {
            let next = index + 1 < sung.count ? sung[index + 1].time : nil
            // Words that do not spell out the line are no use.
            let isMapped = LyricsWordTiming.ranges(of: line.words, in: line.text) != nil
            let words = isMapped ? line.words : []
            let sungEnd = words.map(\.end).max()
                ?? markers.first { $0 > line.time && $0 < next ?? .infinity }
            entries.append(Entry(kind: .line(line.text), start: line.time, sungEnd: sungEnd, words: words))

            guard let next else { break }

            if let sungEnd {
                if next - sungEnd >= Self.minimumBreak {
                    // The finished line rests for a moment before the dots replace it.
                    entries.append(Entry(kind: .interlude, start: sungEnd + LyricsWordTiming.rest))
                }
            } else if next - line.time >= Self.estimatedBreakGap {
                entries.append(Entry(kind: .interlude, start: line.time + Self.estimatedLineLength))
            }
        }

        var showsAt = -Double.infinity
        rows = entries.enumerated().map { index, entry in
            var lead = LyricsWordTiming.lineLead
            // With real word times, the line before stays for as much of its last word as it can.
            if index > 0, let lastWordEnd = entries[index - 1].words.map(\.end).max() {
                lead = LyricsWordTiming.lead(
                    before: entry.start, after: lastWordEnd, lineStart: entries[index - 1].start
                )
            }
            // Never earlier than the row before, which the search relies on.
            showsAt = max(entry.start - lead, showsAt)
            return Row(
                id: index,
                kind: entry.kind,
                start: entry.start,
                end: index + 1 < entries.count ? entries[index + 1].start : nil,
                sungEnd: entry.sungEnd,
                words: entry.words,
                showsAt: showsAt
            )
        }
    }

    /// Row on screen at a playback position, nil before the first one.
    func activeIndex(at time: Double) -> Int? {
        var low = 0
        var high = rows.count
        while low < high {
            let mid = (low + high) / 2
            if rows[mid].showsAt <= time {
                low = mid + 1
            } else {
                high = mid
            }
        }
        return low > 0 ? low - 1 : nil
    }

    /// When the active row next changes, nil once the last row has started.
    func nextChange(after time: Double) -> Double? {
        let next = activeIndex(at: time).map { $0 + 1 } ?? 0
        return next < rows.count ? rows[next].showsAt : nil
    }

    private static func isBreakMarker(_ text: String) -> Bool {
        text.allSatisfy { $0 == "♪" || $0 == "♫" || $0.isWhitespace }
    }
}

/// How the fill moves through a line. Without word times the line is not filled, and
/// a steady pace only decides how one too wide for the strip scrolls.
struct LyricsWordTiming {
    struct Word {
        let range: Range<String.Index>
        /// Seconds from the start of the line.
        let start: Double
        let end: Double
    }

    /// A line takes over this much before its time, so the change is done when the singing starts.
    static let lineLead = 0.6
    /// How long a finished line stays before the dots replace it.
    static let rest = 0.85
    /// Where the words leave less room, the change still starts this early.
    private static let minimumLead = 0.5
    /// Quick lines cannot spare more than this share of their time for it.
    private static let maximumLeadShare = 0.3
    /// How long a filled line stays whole before it starts to fade.
    private static let filledRest = 0.15
    /// The fill waits at the end of a word and crosses the space just before the next one.
    private static let spaceCrossing = 0.08
    /// Share of the time until the next line that singing is assumed to take.
    private static let shareOfGap = 0.8
    /// A long gap is mostly silence, so the line is not taken slower than this.
    private static let secondsPerCharacter = 0.1

    let words: [Word]
    /// How long the line takes to sing.
    let duration: Double

    /// How early the next row may appear when the last word's time is known.
    static func lead(before nextStart: Double, after lastWordEnd: Double, lineStart: Double) -> Double {
        min(max(nextStart - lastWordEnd - filledRest, shortestLead(gap: nextStart - lineStart)), lineLead)
    }

    private static func shortestLead(gap: Double) -> Double {
        min(minimumLead, gap * maximumLeadShare)
    }

    /// Where each timed word sits in the line. Words can be syllables, with no space
    /// between them. Nil unless together they spell out the whole line.
    static func ranges(of words: [Lyricsfile.Word], in text: String) -> [Range<String.Index>]? {
        var cursor = text.startIndex
        var ranges: [Range<String.Index>] = []
        for word in words {
            let part = word.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !part.isEmpty,
                  let range = text.range(of: part, options: .literal, range: cursor..<text.endIndex),
                  text[cursor..<range.lowerBound].allSatisfy(\.isWhitespace)
            else {
                return nil
            }
            ranges.append(range)
            cursor = range.upperBound
        }
        return !ranges.isEmpty && text[cursor...].allSatisfy(\.isWhitespace) ? ranges : nil
    }

    /// Timing from real word times. Nil when they cannot be mapped onto the line.
    init?(text: String, words timed: [Lyricsfile.Word], lineStart: Double, gap: Double?) {
        guard let ranges = Self.ranges(of: timed, in: text) else { return nil }
        let latest = gap ?? .infinity
        // The last word fills in time for the line to leave before the next one.
        let filledBy = gap.map { $0 - Self.shortestLead(gap: $0) - Self.filledRest } ?? .infinity
        func relative(_ time: Double) -> Double {
            min(max(time - lineStart, 0), latest)
        }

        words = ranges.indices.map { index in
            let start = relative(timed[index].start)
            let isLast = index == timed.count - 1
            let limit = isLast ? filledBy : relative(timed[index + 1].start)
            let end = relative(timed[index].end)
            // The last word keeps at least a third of its time.
            let earliest = isLast ? start + (end - start) / 3 : start
            return Word(range: ranges[index], start: start, end: max(min(end, limit), earliest))
        }
        duration = words.last?.end ?? 0
    }

    /// Even pace over the whole line. `gap` is the time until the next row and `sungLength`
    /// the time until the line is known to end. Either is nil when unknown.
    init(text: String, gap: Double?, sungLength: Double? = nil) {
        let slowest = Double(text.count) * Self.secondsPerCharacter
        duration = min(slowest, sungLength ?? .infinity, gap.map { $0 * Self.shareOfGap } ?? .infinity)
        words = [Word(range: text.startIndex..<text.endIndex, start: 0, end: duration)]
    }

    /// Distance the fill has travelled, given where each word starts and ends on screen.
    func fillEdge(at elapsed: Double, spans: [ClosedRange<CGFloat>]) -> CGFloat {
        var time = 0.0
        var edge: CGFloat = 0

        func travel(to target: CGFloat, by end: Double) -> CGFloat {
            let fraction = end > time ? min(max((elapsed - time) / (end - time), 0), 1) : 1
            return edge + (target - edge) * CGFloat(fraction)
        }

        for (word, span) in zip(words, spans) {
            if elapsed < word.start {
                time = max(time, word.start - Self.spaceCrossing)
                return travel(to: span.lowerBound, by: word.start)
            }
            (time, edge) = (word.start, span.lowerBound)
            if elapsed < word.end {
                return travel(to: span.upperBound, by: word.end)
            }
            (time, edge) = (word.end, span.upperBound)
        }
        return edge
    }
}

/// Where a line wider than the strip sits, as a function of how far it has been filled.
enum LyricsScroll {
    /// Width of the faded right edge, which the end of a line has to clear.
    static let trailingFade: CGFloat = 24
    /// The line starts moving once the fill passes this share of the strip.
    private static let anchor: CGFloat = 0.55

    /// With `isStepped` the line moves a page at a time instead of following the fill.
    static func offset(edge: CGFloat, textWidth: CGFloat, stripWidth: CGFloat, isStepped: Bool) -> CGFloat {
        guard textWidth > stripWidth, stripWidth > trailingFade else { return 0 }
        let maximum = textWidth - (stripWidth - trailingFade)
        let target: CGFloat
        if isStepped {
            let page = (stripWidth - trailingFade) * 0.75
            target = (edge / page).rounded(.down) * page
        } else {
            target = edge - stripWidth * anchor
        }
        return min(max(target, 0), maximum)
    }
}

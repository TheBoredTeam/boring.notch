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
    }

    /// Shorter instrumental stretches are not worth a row of their own.
    private static let minimumBreak: Double = 5
    /// Without a break marker, only a gap this long is assumed to be instrumental.
    private static let estimatedBreakGap: Double = 12
    /// LRC has no line end times, so this is a guess at how long a line is sung.
    private static let estimatedLineLength: Double = 6

    let rows: [Row]

    var hasLines: Bool { !rows.isEmpty }

    /// Both inputs must be sorted by time. Lines made only of notes count as break markers.
    init(lines: [(time: Double, text: String)], breakTimes: [Double]) {
        let sung = lines.filter { !Self.isBreakMarker($0.text) }
        let markers = (breakTimes + lines.filter { Self.isBreakMarker($0.text) }.map(\.time)).sorted()

        var entries: [(kind: Kind, start: Double)] = []
        if let first = sung.first, first.time >= Self.minimumBreak {
            entries.append((.interlude, 0))
        }

        for (index, line) in sung.enumerated() {
            entries.append((.line(line.text), line.time))

            guard index + 1 < sung.count else { break }
            let next = sung[index + 1].time

            if let marker = markers.first(where: { $0 > line.time && $0 < next }) {
                if next - marker >= Self.minimumBreak {
                    entries.append((.interlude, marker))
                }
            } else if next - line.time >= Self.estimatedBreakGap {
                entries.append((.interlude, line.time + Self.estimatedLineLength))
            }
        }

        rows = entries.enumerated().map { index, entry in
            Row(
                id: index,
                kind: entry.kind,
                start: entry.start,
                end: index + 1 < entries.count ? entries[index + 1].start : nil
            )
        }
    }

    /// Last row that has started by `time`, nil before the first one.
    func activeIndex(at time: Double) -> Int? {
        var low = 0
        var high = rows.count
        while low < high {
            let mid = (low + high) / 2
            if rows[mid].start <= time {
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
        return next < rows.count ? rows[next].start : nil
    }

    private static func isBreakMarker(_ text: String) -> Bool {
        text.allSatisfy { $0 == "♪" || $0 == "♫" || $0.isWhitespace }
    }
}

/// LRC only times whole lines, so the time of each word is estimated from its length.
struct LyricsWordTiming {
    struct Word {
        let range: Range<String.Index>
        /// Seconds from the start of the line.
        let start: Double
        let end: Double
    }

    private static let secondsPerSyllable = 0.32
    private static let minimumLength: Double = 1
    /// Leaves a short rest before the next line.
    private static let maximumShareOfGap = 0.92
    /// The next line fades in ahead of its time, so this one has to be complete by then.
    private static let handover = 0.3
    /// Slow songs stretch a line, but a long gap is mostly silence.
    private static let maximumStretch = 1.8
    /// Breath after punctuation, in syllables.
    private static let pauseWeight = 0.5
    /// Latin (including Turkish), Cyrillic and Greek vowels, without diacritics.
    private static let vowels = Set("aeiouyıæøœаеиоуыэюяαεηιουω")

    let words: [Word]
    /// How long the line takes to sing.
    let duration: Double

    /// `gap` is the time until the next line, nil when unknown.
    init(text: String, gap: Double?) {
        let ranges = text.split(whereSeparator: \.isWhitespace).map { $0.startIndex..<$0.endIndex }
        var spans: [(range: Range<String.Index>, start: Double, end: Double)] = []
        var total = 0.0
        for (index, range) in ranges.enumerated() {
            let word = text[range]
            let weight = Double(Self.syllableCount(of: word))
            spans.append((range, total, total + weight))
            total += weight
            if index < ranges.count - 1, let last = word.last, ",.?!;".contains(last) {
                total += Self.pauseWeight
            }
        }

        var length = max(total * Self.secondsPerSyllable, Self.minimumLength)
        if let gap {
            let available = max(min(gap * Self.maximumShareOfGap, gap - Self.handover), gap * 0.5, 0)
            // Halfway between the usual pace and the room there is.
            length = min(max((length + available) / 2, length), length * Self.maximumStretch, available)
        }
        duration = length

        let unit = total > 0 ? length / total : 0
        words = spans.map { Word(range: $0.range, start: $0.start * unit, end: $0.end * unit) }
    }

    /// Vowel groups, or the number of characters in scripts that have none.
    static func syllableCount(of word: Substring) -> Int {
        let folded = word.lowercased().folding(options: .diacriticInsensitive, locale: nil)
        var groups = 0
        var isInGroup = false
        for character in folded {
            let isVowel = vowels.contains(character)
            if isVowel && !isInGroup {
                groups += 1
            }
            isInGroup = isVowel
        }
        return groups > 0 ? groups : max(word.filter { $0.isLetter || $0.isNumber }.count, 1)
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

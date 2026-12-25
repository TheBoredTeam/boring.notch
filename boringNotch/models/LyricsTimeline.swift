//
//  LyricsTimeline.swift
//  boringNotch
//

import Foundation
import NaturalLanguage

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
        /// Real word times, empty when they have to be estimated.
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
    /// Decides how syllables are counted. Detected once for the whole song.
    let isEnglish: Bool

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
            // A line with real word times is not taken away before its last word.
            if index > 0, let lastWordEnd = entries[index - 1].words.map(\.end).max() {
                lead = LyricsWordTiming.lead(before: entry.start, after: lastWordEnd)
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

        let text = sung.map(\.text).joined(separator: "\n")
        isEnglish = NLLanguageRecognizer.dominantLanguage(for: text) == .english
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

/// LRC only times whole lines, so the time of each word is estimated from its length.
struct LyricsWordTiming {
    struct Word {
        let range: Range<String.Index>
        /// Seconds from the start of the line.
        let start: Double
        let end: Double
    }

    /// A line appears this much before its time, so it has faded in when the singing starts.
    static let lineLead = 0.25
    /// The estimated playback position trails the player by about this much.
    /// Real word times need no correction, since LRCLIB's run early by a similar amount.
    static let fillAdvance = 0.15
    /// How long a filled line should stay before it fades.
    private static let minimumHold = 0.45
    /// Room to leave between the end of the fill and the start of the next row.
    static let rest = lineLead + fillAdvance + minimumHold
    /// With real word times the finished line rests at least this long, if there is room.
    private static let minimumWordRest = 0.3
    /// Without that room, the last word fills this much sooner instead.
    private static let tightWordRest = 0.2
    /// The fill waits at the end of a word and crosses the space just before the next one.
    private static let spaceCrossing = 0.08
    /// Quick lines cannot spare the whole rest, so they keep at least this share of their time.
    private static let minimumShareOfGap = 0.55
    /// Where the end of the line has to be guessed, it does not run right up to the next one.
    private static let maximumShareOfGap = 0.82
    /// Slow songs stretch a line, but a long gap is mostly silence.
    private static let maximumStretch = 1.35
    private static let secondsPerWeight = 0.32
    private static let minimumLength: Double = 1
    private static let syllableWeight = 0.7
    private static let letterWeight = 0.1
    /// Singers draw out the end of a phrase.
    private static let lastWordWeight = 0.5
    /// Breath after punctuation.
    private static let pauseWeight = 0.5
    /// Latin (including Turkish), Cyrillic and Greek vowels, without diacritics.
    private static let vowels = Set("aeiouyıæøœаеиоуыэюяαεηιουω")

    let words: [Word]
    /// How long the line takes to sing.
    let duration: Double
    /// How far the fill runs ahead of the estimated playback position.
    let advance: Double

    /// How early the next row may appear when the last word's time is known.
    static func lead(before nextStart: Double, after lastWordEnd: Double) -> Double {
        min(max(nextStart - lastWordEnd - minimumWordRest, 0), lineLead)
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
        // Without a lead, the line leaves when the next one starts.
        let latest = gap ?? .infinity
        func relative(_ time: Double) -> Double {
            min(max(time - lineStart, 0), latest)
        }

        words = ranges.indices.map { index in
            let start = relative(timed[index].start)
            let isLast = index == timed.count - 1
            let limit = isLast ? latest - Self.tightWordRest : relative(timed[index + 1].start)
            let end = relative(timed[index].end)
            // The last word keeps at least half its time.
            let earliest = isLast ? (start + end) / 2 : start
            return Word(range: ranges[index], start: start, end: max(min(end, limit), earliest))
        }
        duration = words.last?.end ?? 0
        advance = 0
    }

    /// `gap` is the time until the next row and `sungLength` the time until the
    /// line is known to end. Either is nil when unknown.
    init(text: String, gap: Double?, sungLength: Double? = nil, isEnglish: Bool = false) {
        let ranges = text.split(whereSeparator: \.isWhitespace).map { $0.startIndex..<$0.endIndex }
        var spans: [(range: Range<String.Index>, start: Double, end: Double)] = []
        var total = 0.0
        for (index, range) in ranges.enumerated() {
            let word = text[range]
            let isLast = index == ranges.count - 1
            let weight = Self.syllableWeight * Double(Self.syllableCount(of: word, isEnglish: isEnglish))
                + Self.letterWeight * Double(word.filter { $0.isLetter || $0.isNumber }.count)
                + (isLast ? Self.lastWordWeight : 0)
            spans.append((range, total, total + weight))
            total += weight

            let punctuation = word.last { !"\"'”’»)]".contains($0) }
            if !isLast, let punctuation, ",.?!;".contains(punctuation) {
                total += Self.pauseWeight
            }
        }

        let usual = max(total * Self.secondsPerWeight, Self.minimumLength)
        let latest = gap.map { max($0 - Self.rest, $0 * Self.minimumShareOfGap, 0) }
        let length: Double
        if let sungLength {
            length = min(sungLength, latest ?? sungLength)
        } else if let gap, let latest {
            let available = min(latest, max(gap * Self.maximumShareOfGap, gap * Self.minimumShareOfGap))
            // Halfway between the usual pace and the room there is.
            length = min(max((usual + available) / 2, usual), usual * Self.maximumStretch, available)
        } else {
            length = usual
        }
        duration = length
        advance = Self.fillAdvance

        let unit = total > 0 ? length / total : 0
        words = spans.map { Word(range: $0.range, start: $0.start * unit, end: $0.end * unit) }
    }

    /// Vowel groups, or the number of characters in scripts that have none.
    static func syllableCount(of word: Substring, isEnglish: Bool = false) -> Int {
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
        if groups > 1 && isEnglish && hasSilentEnding(folded.filter(\.isLetter)) {
            groups -= 1
        }
        return groups > 0 ? groups : max(word.filter { $0.isLetter || $0.isNumber }.count, 1)
    }

    /// The unspoken "e" of "love", "loved" and "times".
    private static func hasSilentEnding(_ word: String) -> Bool {
        func isConsonant(_ character: Character?) -> Bool {
            character.map { !vowels.contains($0) } ?? false
        }
        let stem: Substring
        if word.hasSuffix("e") {
            stem = word.dropLast()
        } else if word.hasSuffix("ed") {
            stem = word.dropLast(2)
            if stem.last == "t" || stem.last == "d" { return false }
        } else if word.hasSuffix("es") {
            stem = word.dropLast(2)
            if let last = stem.last, "szxcg".contains(last) { return false }
            if stem.hasSuffix("ch") || stem.hasSuffix("sh") { return false }
        } else {
            return false
        }
        // "little" and "tables" sound their last syllable.
        if stem.last == "l" && isConsonant(stem.dropLast().last) { return false }
        return isConsonant(stem.last)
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

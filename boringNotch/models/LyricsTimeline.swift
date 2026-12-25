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
        /// When a line stops being sung, nil unless a break marker says so.
        let sungEnd: Double?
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

    /// Both inputs must be sorted by time. Lines made only of notes count as break markers.
    init(lines: [(time: Double, text: String)], breakTimes: [Double]) {
        let sung = lines.filter { !Self.isBreakMarker($0.text) }
        let markers = (breakTimes + lines.filter { Self.isBreakMarker($0.text) }.map(\.time)).sorted()

        var entries: [(kind: Kind, start: Double, sungEnd: Double?)] = []
        if let first = sung.first, first.time >= Self.minimumBreak {
            entries.append((.interlude, 0, nil))
        }

        for (index, line) in sung.enumerated() {
            let next = index + 1 < sung.count ? sung[index + 1].time : nil
            let marker = markers.first { $0 > line.time && $0 < next ?? .infinity }
            entries.append((.line(line.text), line.time, marker))

            guard let next else { break }

            if let marker {
                if next - marker >= Self.minimumBreak {
                    // The finished line rests for a moment before the dots replace it.
                    entries.append((.interlude, marker + LyricsWordTiming.rest, nil))
                }
            } else if next - line.time >= Self.estimatedBreakGap {
                entries.append((.interlude, line.time + Self.estimatedLineLength, nil))
            }
        }

        rows = entries.enumerated().map { index, entry in
            Row(
                id: index,
                kind: entry.kind,
                start: entry.start,
                end: index + 1 < entries.count ? entries[index + 1].start : nil,
                sungEnd: entry.sungEnd
            )
        }

        let text = sung.map(\.text).joined(separator: "\n")
        isEnglish = NLLanguageRecognizer.dominantLanguage(for: text) == .english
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

    /// A line appears this much before its time, so it has faded in when the singing starts.
    static let lineLead = 0.25
    /// The estimated playback position trails the player by about this much.
    static let fillAdvance = 0.15
    /// How long a filled line should stay before it fades.
    private static let minimumHold = 0.45
    /// Room to leave between the end of the fill and the start of the next row.
    static let rest = lineLead + fillAdvance + minimumHold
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

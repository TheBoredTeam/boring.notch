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

/// How a line that does not fit travels past the strip while it is sung.
struct LyricsPan: Equatable {
    /// Width of the faded right edge, which the end of a line has to clear.
    static let trailingFade: CGFloat = 24
    /// Used when the line has no known end.
    private static let openEndedSpeed: CGFloat = 50
    private static let openEndedHold: Double = 1.5

    let distance: CGFloat
    /// Seconds into the line at which the travel starts and ends.
    let hold: Double
    let finish: Double

    /// Nil when the line fits.
    init?(textWidth: CGFloat, stripWidth: CGFloat, start: Double, end: Double?) {
        let distance = textWidth - (stripWidth - Self.trailingFade)
        guard textWidth > stripWidth, distance > 0 else { return nil }
        self.distance = distance

        if let end, end > start {
            // Arriving a little early leaves time to read the end.
            hold = (end - start) * 0.2
            finish = (end - start) * 0.9
        } else {
            hold = Self.openEndedHold
            finish = Self.openEndedHold + Double(distance / Self.openEndedSpeed)
        }
    }

    func offset(at elapsed: Double) -> CGFloat {
        guard finish > hold else { return distance }
        return distance * CGFloat(min(max((elapsed - hold) / (finish - hold), 0), 1))
    }
}

//
//  NotchAvoidance.swift
//  boringNotch
//
//  Decides how a notch that is drawn wider than it is gets along with what macOS puts beside it.
//

import Foundation

/// What macOS draws beside the notch of a display. Positions are relative to the display's left edge.
struct NotchSurroundings: Equatable {
    struct Span: Equatable {
        var minX: Double
        var maxX: Double

        func overlaps(_ other: Span) -> Bool {
            maxX > other.minX && minX < other.maxX
        }
    }

    /// The middle of the display, which is where the notch is drawn around. The hardware's isn't
    /// necessarily in the very middle.
    var center: Double

    /// The span the hardware's notch covers.
    var notch: Span

    /// The system's own control («) for the items it folds away beside the notch.
    var overflow: Span?

    /// The items' spans, without the overflow control.
    var items: [Span]
}

struct NotchAvoidance: Equatable {
    /// Something that can be clicked in place of the overflow control.
    struct StandIn: Equatable {
        var span: NotchSurroundings.Span

        /// Whether there isn't enough to be seen of the control itself.
        var isDrawn: Bool
    }

    /// Whether the notch has to be drawn no wider than it is.
    var isNarrow: Bool

    var standIn: StandIn?

    /// Nothing is in the way.
    static let none = NotchAvoidance(isNarrow: false, standIn: nil)
    static let narrow = NotchAvoidance(isNarrow: true, standIn: nil)

    /// The part of the overflow control that has to be left for it to be recognized.
    private static let recognizablePart = 1.0 / 3

    /// The distance between the notch and a stand-in that's drawn.
    private static let gap = 2.0

    /// - Parameter wideWidth: How wide the notch would like to be.
    static func resolve(_ surroundings: NotchSurroundings, wideWidth: Double) -> NotchAvoidance {
        // While the folded items are shown, they take whatever room there is on either side.
        if showsFoldedItems(surroundings) {
            return .narrow
        }
        let wide = wideSpan(surroundings, wideWidth: wideWidth)
        let items = drawnItems(in: surroundings)
        guard !items.contains(where: { $0.overlaps(wide) }) else {
            return .narrow
        }
        guard let overflow = surroundings.overflow, overflow.overlaps(wide) else {
            return .none
        }
        let width = overflow.maxX - overflow.minX
        let isOnRight = overflow.minX + overflow.maxX >= 2 * surroundings.center
        let visible = isOnRight ? overflow.maxX - wide.maxX : wide.minX - overflow.minX
        let isRecognizable = visible >= width * recognizablePart

        // If it can be recognized, it's as if the control had been moved by what's covered of it.
        // What's left of it takes clicks itself, so this starts where it ends. Otherwise, all of
        // it is drawn next to the notch.
        let start: Double
        let length: Double
        if isRecognizable {
            start = isOnRight ? overflow.maxX : overflow.minX
            length = width - visible
        } else {
            start = isOnRight ? wide.maxX + gap : wide.minX - gap
            length = width
        }
        let span = isOnRight
            ? NotchSurroundings.Span(minX: start, maxX: start + length)
            : NotchSurroundings.Span(minX: start - length, maxX: start)
        if items.contains(where: { $0.overlaps(span) }) {
            return isRecognizable ? .none : .narrow
        }
        return NotchAvoidance(isNarrow: false, standIn: StandIn(span: span, isDrawn: !isRecognizable))
    }

    /// What the wide notch covers, which is no less than the hardware's does.
    private static func wideSpan(_ surroundings: NotchSurroundings, wideWidth: Double) -> NotchSurroundings.Span {
        NotchSurroundings.Span(
            minX: min(surroundings.notch.minX, surroundings.center - wideWidth / 2),
            maxX: max(surroundings.notch.maxX, surroundings.center + wideWidth / 2)
        )
    }

    /// Whether the items that don't fit beside the notch are shown.
    ///
    /// The control has an identifier for either state, but on macOS 27.2 it sticks with the one
    /// it had when the bar was first drawn, whichever that was. Where the items are doesn't lie:
    /// folded away, they are stacked behind the control, and otherwise they are on the other side
    /// of the notch (measured with eight of them).
    private static func showsFoldedItems(_ surroundings: NotchSurroundings) -> Bool {
        guard let overflow = surroundings.overflow else {
            return false
        }
        let items = surroundings.items.filter { $0.maxX - $0.minX > 4 }
        let middle = (overflow.minX + overflow.maxX) / 2
        let isStacked = items.contains { $0.minX <= middle && $0.maxX >= middle }
        let isOnOtherSide = items.contains { item in
            middle >= surroundings.center
                ? item.maxX <= surroundings.notch.minX + 1
                : item.minX >= surroundings.notch.maxX - 1
        }
        return !isStacked && isOnOtherSide
    }

    /// The items there is something to see of.
    private static func drawnItems(in surroundings: NotchSurroundings) -> [NotchSurroundings.Span] {
        let notch = surroundings.notch
        return surroundings.items.filter { item in
            guard item.maxX - item.minX > 1 else {
                return false
            }
            // Laid out across the notch, which draws nothing.
            guard item.maxX <= notch.minX + 1 || item.minX >= notch.maxX - 1 else {
                return false
            }
            // Folded away behind the control (measured on macOS 27.2, with the control at 1051 to
            // 1069 and the items around 1042 to 1071).
            return surroundings.overflow.map { !item.overlaps($0) } ?? true
        }
    }
}

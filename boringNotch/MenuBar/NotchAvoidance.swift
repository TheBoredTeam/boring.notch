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

        func contains(_ x: Double) -> Bool {
            x >= minX && x <= maxX
        }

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

    /// The spans of the active application's menus, as far as they are in this display's bar.
    var menus: [Span] = []
}

enum NotchSide {
    case left, right
}

struct NotchAvoidance: Equatable {
    /// Whether the notch has to be drawn no wider than it is.
    var isNarrow: Bool

    /// The sides on which the wide notch covers something in the menu bar. It's drawn wide
    /// nevertheless, and uncovers a side when the pointer comes in from there.
    var coveredSides: Set<NotchSide>

    /// - Parameter wideWidth: How wide the notch would like to be.
    static func resolve(_ surroundings: NotchSurroundings, wideWidth: Double) -> NotchAvoidance {
        let wide = wideSpan(surroundings, wideWidth: wideWidth)
        let notch = surroundings.notch
        let drawn = drawnItems(in: surroundings) + surroundings.menus + (surroundings.overflow.map { [$0] } ?? [])
        let covered = drawn.filter { $0.overlaps(wide) }.compactMap { span -> NotchSide? in
            // What's behind the hardware's notch can't be uncovered.
            if span.minX < notch.minX, span.minX < surroundings.center {
                return .left
            }
            return span.maxX > notch.maxX ? .right : nil
        }
        return NotchAvoidance(
            // While the folded items are shown, they take whatever room there is on either side.
            isNarrow: showsFoldedItems(surroundings),
            coveredSides: Set(covered)
        )
    }

    /// What the wide notch covers, which is no less than the hardware's does.
    static func wideSpan(_ surroundings: NotchSurroundings, wideWidth: Double) -> NotchSurroundings.Span {
        NotchSurroundings.Span(
            minX: min(surroundings.notch.minX, surroundings.center - wideWidth / 2),
            maxX: max(surroundings.notch.maxX, surroundings.center + wideWidth / 2)
        )
    }

    /// Whether the items that don't fit beside the notch are shown.
    ///
    /// The control has an identifier for either state, but on macOS 27.2 it sticks with the one
    /// it had when the bar was first drawn, whichever that was. Where the items are doesn't lie:
    /// folded away, they are stacked behind the control. An item on the opposite side of the
    /// notch is evidence they are shown even if another item still overlaps the control.
    private static func showsFoldedItems(_ surroundings: NotchSurroundings) -> Bool {
        guard let overflow = surroundings.overflow else {
            return false
        }
        let items = surroundings.items.filter { $0.maxX - $0.minX > 4 }
        let middle = (overflow.minX + overflow.maxX) / 2
        let isOnOtherSide = items.contains { item in
            middle >= surroundings.center
                ? item.maxX <= surroundings.notch.minX + 1
                : item.minX >= surroundings.notch.maxX - 1
        }
        return isOnOtherSide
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

/// Tells which side the pointer has come in from.
struct NotchPointer: Equatable {
    /// How far from the wide notch the pointer has it uncover that side already.
    static let margin = 12.0

    private enum Origin {
        case left, right, notch, elsewhere
    }

    /// The side to uncover.
    private(set) var revealedSide: NotchSide?

    private var origin = Origin.elsewhere

    /// Whether the pointer is on the hardware's notch.
    private(set) var isOnNotch = false

    /// - Parameters:
    ///   - x: Where the pointer is, relative to the display's left edge.
    ///   - isInBar: Whether it's at the height of the menu bar.
    ///   - isNarrow: Whether the notch is narrow, so that there's nothing to slide onto beside it.
    mutating func move(
        toX x: Double,
        isInBar: Bool,
        notch: NotchSurroundings.Span,
        wide: NotchSurroundings.Span,
        coveredSides: Set<NotchSide>,
        isNarrow: Bool
    ) {
        revealedSide = nil
        isOnNotch = isInBar && notch.contains(x)
        let side: NotchSide
        if x < notch.minX {
            side = .left
        } else if x > notch.maxX {
            side = .right
        } else {
            // On it, everything is as if there were nothing behind it. Below it, it isn't
            // approached from either side.
            origin = isInBar ? .notch : .elsewhere
            return
        }
        let sideOrigin: Origin = side == .left ? .left : .right
        let distance = side == .left ? wide.minX - x : x - wide.maxX
        if distance > 0 {
            origin = sideOrigin
        } else if !isInBar {
            // Entering the covered right-hand activity from below should reveal it too.
            // Keep the left-hand behavior unchanged.
            origin = side == .right ? .right : .elsewhere
        } else if isNarrow {
            // What's uncovered already stays so once the notch may be wide again.
            origin = sideOrigin
        }
        // The right activity may be entered between pointer samples (including from below).
        // Its current position is enough to reveal a covered right side.
        if side == .right && isInBar && coveredSides.contains(.right) {
            origin = .right
        }
        if isInBar, origin == sideOrigin, distance <= Self.margin, isNarrow || coveredSides.contains(side) {
            revealedSide = side
        }
    }
}

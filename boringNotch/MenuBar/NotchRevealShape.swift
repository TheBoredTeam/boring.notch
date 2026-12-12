//
//  NotchRevealShape.swift
//  boringNotch
//

import SwiftUI

/// Draws a shape back to the edge of the hardware's notch on one side or both, which uncovers what
/// is in the menu bar there. The shape has to be centered on the display.
struct NotchRevealShape<Base: Shape>: Shape {
    var base: Base

    /// How far the hardware's notch extends from the middle of the display.
    var extents: NotchExtents

    /// How much of either side is uncovered, from 0 to 1.
    var left: CGFloat
    var right: CGFloat

    init(_ base: Base, extents: NotchExtents, revealed: NotchSide?) {
        self.base = base
        self.extents = extents
        self.left = revealed == .left ? 1 : 0
        self.right = revealed == .right ? 1 : 0
    }

    var animatableData: AnimatablePair<Base.AnimatableData, AnimatablePair<CGFloat, CGFloat>> {
        get { .init(base.animatableData, .init(left, right)) }
        set {
            base.animatableData = newValue.first
            left = newValue.second.first
            right = newValue.second.second
        }
    }

    func path(in rect: CGRect) -> Path {
        let minX = rect.minX + max(0, rect.width / 2 - extents.left) * left
        let maxX = rect.maxX - max(0, rect.width / 2 - extents.right) * right
        return base.path(in: CGRect(x: minX, y: rect.minY, width: max(0, maxX - minX), height: rect.height))
    }
}

struct NotchExtents: Equatable {
    var left: CGFloat = 0
    var right: CGFloat = 0
}

import XCTest
@testable import boringNotch

final class NotchAvoidanceTests: XCTestCase {
    func testPointerRevealsCoveredSideAndRestoresAfterLeaving() {
        let notch = NotchSurroundings.Span(minX: 450, maxX: 550)
        let bar = NotchSurroundings(center: 500, notch: notch,
            overflow: .init(minX: 560, maxX: 580),
            items: [.init(minX: 410, maxX: 440)])
        let decision = NotchAvoidance.resolve(bar, wideWidth: 200)
        XCTAssertEqual(decision.coveredSides, [.left, .right])
        var pointer = NotchPointer()
        let wide = NotchAvoidance.wideSpan(bar, wideWidth: 200)
        pointer.move(toX: 380, isInBar: true, notch: notch, wide: wide, coveredSides: decision.coveredSides, isNarrow: false)
        pointer.move(toX: 430, isInBar: true, notch: notch, wide: wide, coveredSides: decision.coveredSides, isNarrow: false)
        XCTAssertEqual(pointer.revealedSide, .left)
        pointer.move(toX: 500, isInBar: true, notch: notch, wide: wide, coveredSides: decision.coveredSides, isNarrow: false)
        XCTAssertNil(pointer.revealedSide)
        XCTAssertTrue(pointer.isOnNotch)
        pointer.move(toX: 620, isInBar: true, notch: notch, wide: wide, coveredSides: decision.coveredSides, isNarrow: false)
        pointer.move(toX: 575, isInBar: true, notch: notch, wide: wide, coveredSides: decision.coveredSides, isNarrow: false)
        XCTAssertEqual(pointer.revealedSide, .right)
        pointer.move(toX: 575, isInBar: false, notch: notch, wide: wide, coveredSides: decision.coveredSides, isNarrow: false)
        XCTAssertNil(pointer.revealedSide)
    }

    func testFoldedItemsNarrowTheNotchWhenExpanded() {
        let bar = NotchSurroundings(center: 500, notch: .init(minX: 450, maxX: 550),
            overflow: .init(minX: 560, maxX: 580), items: [.init(minX: 400, maxX: 420)])
        XCTAssertTrue(NotchAvoidance.resolve(bar, wideWidth: 200).isNarrow)
    }
    func testExpandedItemsRemainDetectedWhenAnItemOverlapsOverflow() {
        let notch = NotchSurroundings.Span(minX: 450, maxX: 550)
        let overflow = NotchSurroundings.Span(minX: 560, maxX: 580)
        let stacked = NotchSurroundings.Span(minX: 555, maxX: 585)
        var bar = NotchSurroundings(center: 500, notch: notch, overflow: overflow,
                                    items: [stacked, .init(minX: 420, maxX: 440)])
        XCTAssertTrue(NotchAvoidance.resolve(bar, wideWidth: 200).isNarrow)
        bar.items = [stacked]
        XCTAssertFalse(NotchAvoidance.resolve(bar, wideWidth: 200).isNarrow)
    }

    func testRightSideRevealsWhenApproachedFromBelow() {
        let notch = NotchSurroundings.Span(minX: 450, maxX: 550)
        let wide = NotchSurroundings.Span(minX: 400, maxX: 600)
        var direct = NotchPointer()
        direct.move(toX: 570, isInBar: true, notch: notch, wide: wide, coveredSides: [.right], isNarrow: false)
        XCTAssertEqual(direct.revealedSide, .right)
        var pointer = NotchPointer()
        pointer.move(toX: 570, isInBar: false, notch: notch, wide: wide, coveredSides: [.right], isNarrow: false)
        XCTAssertNil(pointer.revealedSide)
        pointer.move(toX: 570, isInBar: true, notch: notch, wide: wide, coveredSides: [.right], isNarrow: false)
        XCTAssertEqual(pointer.revealedSide, .right)
        pointer.move(toX: 570, isInBar: false, notch: notch, wide: wide, coveredSides: [.right], isNarrow: false)
        XCTAssertNil(pointer.revealedSide)
        pointer.move(toX: 570, isInBar: true, notch: notch, wide: wide, coveredSides: [], isNarrow: false)
        XCTAssertNil(pointer.revealedSide)
    }

}

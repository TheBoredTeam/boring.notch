//
//  DragDetectorTests.swift
//  boringNotchTests
//
//  SPDX-License-Identifier: GPL-3.0-only
//

import XCTest
@testable import boringNotch

final class DragDetectorTests: XCTestCase {
    // 640x190 region at the top center of a 1512x982 screen.
    private let detector = DragDetector(
        notchRegion: CGRect(x: 436, y: 792, width: 640, height: 190),
        screenFrame: CGRect(x: 0, y: 0, width: 1512, height: 982)
    )

    func testBookmarkDragStartingUnderNotchIsIgnored() {
        XCTAssertFalse(detector.canTriggerNotchRegion(dragStart: CGPoint(x: 756, y: 880), containsFiles: false))
    }

    func testBookmarkDragStartingBesideRegionIsIgnored() {
        XCTAssertFalse(detector.canTriggerNotchRegion(dragStart: CGPoint(x: 100, y: 880), containsFiles: false))
    }

    func testLinkDragStartingInPageContentIsAllowed() {
        XCTAssertTrue(detector.canTriggerNotchRegion(dragStart: CGPoint(x: 756, y: 400), containsFiles: false))
    }

    func testFileDragStartingNearTopIsAllowed() {
        XCTAssertTrue(detector.canTriggerNotchRegion(dragStart: CGPoint(x: 756, y: 880), containsFiles: true))
    }

    func testLinkDragStartingOnAnotherDisplayIsAllowed() {
        XCTAssertTrue(detector.canTriggerNotchRegion(dragStart: CGPoint(x: 2000, y: 880), containsFiles: false))
    }
}

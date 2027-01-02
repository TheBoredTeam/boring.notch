//
//  PinNotchTests.swift
//  boringNotchTests
//

import Defaults
import XCTest

@testable import boringNotch

@MainActor
final class PinNotchTests: XCTestCase {
    private var wasFirstLaunch = false
    private var wasCompactMode = false

    override func setUp() async throws {
        wasFirstLaunch = BoringViewCoordinator.shared.firstLaunch
        BoringViewCoordinator.shared.firstLaunch = false
        wasCompactMode = Defaults[.compactMode]
        Defaults[.compactMode] = false
    }

    override func tearDown() async throws {
        BoringViewCoordinator.shared.firstLaunch = wasFirstLaunch
        Defaults[.compactMode] = wasCompactMode
    }

    private func makeOpenNotch(pinned: Bool) -> BoringViewModel {
        let viewModel = BoringViewModel(camera: CameraModel())
        XCTAssertTrue(viewModel.open())
        viewModel.isPinned = pinned
        return viewModel
    }

    func testAutomaticCloseKeepsPinnedNotchOpen() {
        let viewModel = makeOpenNotch(pinned: true)

        viewModel.closeIfUnpinned()

        XCTAssertEqual(viewModel.notchState, .open)
        XCTAssertTrue(viewModel.isPinned)
    }

    func testAutomaticCloseClosesUnpinnedNotch() {
        let viewModel = makeOpenNotch(pinned: false)

        viewModel.closeIfUnpinned()

        XCTAssertEqual(viewModel.notchState, .closed)
    }

    func testExplicitCloseClosesAndUnpinsNotch() {
        let viewModel = makeOpenNotch(pinned: true)

        viewModel.close()

        XCTAssertEqual(viewModel.notchState, .closed)
        XCTAssertFalse(viewModel.isPinned)
    }

    func testCompactModeIgnoresPinBecauseItHasNoPinButton() {
        let viewModel = makeOpenNotch(pinned: true)
        Defaults[.compactMode] = true

        viewModel.closeIfUnpinned()

        XCTAssertEqual(viewModel.notchState, .closed)
    }

    func testLockingScreenClosesPinnedNotch() {
        let windowManager = NotchWindowManager(camera: CameraModel())
        XCTAssertTrue(windowManager.primaryViewModel.open())
        windowManager.primaryViewModel.isPinned = true

        windowManager.screenLocked()

        XCTAssertEqual(windowManager.primaryViewModel.notchState, .closed)
        XCTAssertFalse(windowManager.primaryViewModel.isPinned)
    }

    func testRepositioningKeepsPinnedNotchAtOpenSize() {
        let windowManager = NotchWindowManager(camera: CameraModel())
        defer { windowManager.cleanupWindows() }
        XCTAssertTrue(windowManager.primaryViewModel.open())
        windowManager.primaryViewModel.isPinned = true

        windowManager.adjustWindowPosition()

        XCTAssertEqual(windowManager.primaryViewModel.notchSize, openNotchSize)
    }
}

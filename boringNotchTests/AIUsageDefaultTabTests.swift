// SPDX-License-Identifier: GPL-3.0-only

import Defaults
import XCTest
@testable import boringNotch

@MainActor
final class AIUsageDefaultTabTests: XCTestCase {
    func testUsageDefaultAppliesOnlyWhenTheNormalNotchOpens() {
        let coordinator = BoringViewCoordinator.shared
        let store = AIUsageStore.shared
        let firstLaunch = coordinator.firstLaunch
        let openUsage = coordinator.openUsageByDefault
        let current = coordinator.currentView
        let compactMode = Defaults[.compactMode]
        let locked = store.isLocked
        defer {
            coordinator.firstLaunch = firstLaunch
            coordinator.openUsageByDefault = openUsage
            coordinator.currentView = current
            Defaults[.compactMode] = compactMode
            store.setLocked(locked)
        }
        coordinator.firstLaunch = false

        let cases: [(enabled: Bool, compact: Bool, locked: Bool, tab: NotchViews)] = [
            (true, false, false, .usage),
            (false, false, false, .home),
            (true, true, false, .home),
            (true, false, true, .home),
        ]
        for scenario in cases {
            coordinator.currentView = .home
            coordinator.openUsageByDefault = scenario.enabled
            Defaults[.compactMode] = scenario.compact
            store.setLocked(scenario.locked)
            let model = BoringViewModel(camera: CameraModel())
            XCTAssertTrue(model.open())
            XCTAssertEqual(coordinator.currentView, scenario.tab)
        }
    }
}

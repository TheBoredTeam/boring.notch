//
//  TabSelectionView.swift
//  boringNotch
//
//  Created by Hugo Persson on 2024-08-25.
//

import Defaults
import SwiftUI

struct TabModel: Identifiable {
    var id: String { label }
    let label: String
    let icon: String
    let view: NotchViews
}

let tabs = [
    TabModel(label: "Home", icon: "house.fill", view: .home),
    TabModel(label: "Shelf", icon: "tray.fill", view: .shelf),
    TabModel(label: "Display", icon: "sun.max.fill", view: .display),
    TabModel(label: "Amphetamine", icon: "pill.fill", view: .awake),
    TabModel(label: "Windows", icon: "macwindow.on.rectangle", view: .windows)
]

struct TabSelectionView: View {
    @ObservedObject var coordinator = BoringViewCoordinator.shared
    @ObservedObject private var displayManager = ExternalDisplayManager.shared
    @Default(.boringShelf) private var boringShelf
    @ObservedObject private var amphetamine = AmphetamineManager.shared
    @Default(.showDisplayTab) private var showDisplayTab
    @Default(.showAwakeTab) private var showAwakeTab
    @Default(.showWindowsTab) private var showWindowsTab
    @Namespace var animation

    private var visibleTabs: [TabModel] {
        tabs.filter { tab in
            switch tab.view {
            case .home: true
            case .shelf: boringShelf
            case .display: showDisplayTab && !displayManager.displays.isEmpty
            case .awake: showAwakeTab && amphetamine.isInstalled
            case .windows: showWindowsTab
            }
        }
    }

    /// Narrow enough for every tab to fit in one line beside the camera.
    static let tabWidth: CGFloat = 35

    var body: some View {
        HStack(spacing: 0) {
            // Home on its own is not a choice, so show nothing.
            ForEach(visibleTabs.count > 1 ? visibleTabs : []) { tab in
                let isSelected = tab.view == coordinator.currentView
                TabButton(label: tab.label, icon: tab.icon, selected: isSelected) {
                    coordinator.show(tab.view)
                }
                .foregroundStyle(isSelected ? .white : .gray)
                .background {
                    if isSelected {
                        Capsule()
                            .fill(Color(nsColor: .secondarySystemFill))
                            .matchedGeometryEffect(id: "capsule", in: animation)
                    }
                }
                .help(tab.label)
                .accessibilityLabel(tab.label)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
                .transition(.scale(scale: 0.6).combined(with: .opacity))
            }
        }
        .animation(Motion.tab, value: visibleTabs.map(\.label))
    }
}

#Preview {
    BoringHeader().environmentObject(BoringViewModel(camera: CameraModel()))
}

//
//  TabSelectionView.swift
//  boringNotch
//
//  Created by Hugo Persson on 2024-08-25.
//

import Defaults
import SwiftUI

struct TabModel: Identifiable {
    // Keyed by view so a tab keeps its identity when the list is rebuilt.
    var id: NotchViews { view }
    let label: String
    let icon: String
    let view: NotchViews
}

/// Tabs shown in the notch header. Optional tabs only appear while their
/// feature is enabled in Settings.
func visibleTabs(shelfEnabled: Bool, statsEnabled: Bool) -> [TabModel] {
    var result = [TabModel(label: "Home", icon: "house.fill", view: .home)]
    if shelfEnabled {
        result.append(TabModel(label: "Shelf", icon: "tray.fill", view: .shelf))
    }
    if statsEnabled {
        result.append(TabModel(label: "Stats", icon: "cpu", view: .stats))
    }
    return result
}

struct TabSelectionView: View {
    @ObservedObject var coordinator = BoringViewCoordinator.shared
    @Default(.boringShelf) private var shelfEnabled
    @Default(.systemStatsEnabled) private var statsEnabled
    @Namespace var animation
    var body: some View {
        HStack(spacing: 0) {
            ForEach(visibleTabs(shelfEnabled: shelfEnabled, statsEnabled: statsEnabled)) { tab in
                    TabButton(label: tab.label, icon: tab.icon, selected: coordinator.currentView == tab.view) {
                        withAnimation(.smooth) {
                            coordinator.currentView = tab.view
                        }
                    }
                    .frame(height: 26)
                    .foregroundStyle(tab.view == coordinator.currentView ? .white : .gray)
                    .background {
                        if tab.view == coordinator.currentView {
                            Capsule()
                                .fill(coordinator.currentView == tab.view ? Color(nsColor: .secondarySystemFill) : Color.clear)
                                .matchedGeometryEffect(id: "capsule", in: animation)
                        } else {
                            Capsule()
                                .fill(coordinator.currentView == tab.view ? Color(nsColor: .secondarySystemFill) : Color.clear)
                                .matchedGeometryEffect(id: "capsule", in: animation)
                                .hidden()
                        }
                    }
            }
        }
        .clipShape(Capsule())
    }
}

#Preview {
    BoringHeader().environmentObject(BoringViewModel(camera: CameraModel()))
}

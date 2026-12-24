import Observation
import SakinaKit
import SwiftUI

@MainActor
@Observable
final class WorshipNotchState {
    struct Scope: ViewModifier {
        let notchState: NotchState

        @State private var worshipState = WorshipNotchState()

        func body(content: Content) -> some View {
            content
                .environment(worshipState)
                .onChange(of: notchState) {
                    switch notchState {
                    case .closed: worshipState.chosenAdhkarSet = nil
                    case .open: worshipState.openings += 1
                    }
                }
        }
    }

    var chosenAdhkarSet: AdhkarSetID?
    private(set) var openings = 0
}

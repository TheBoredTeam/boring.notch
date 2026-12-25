import SakinaKit
import SwiftUI

@MainActor
final class PowerActivity: NotchActivityContent {
    let id = NotchActivityID.power
    private let battery = BatteryStatusViewModel.shared

    func wings(in context: NotchContext) -> NotchWings? {
        guard context.vm.effectiveClosedNotchHeight > 0 else { return nil }
        return .sides(
            width: nil,
            gap: context.vm.closedNotchSize.width + 10,
            leading: AnyView(PowerStatus(battery: battery)),
            trailing: AnyView(PowerLevel(battery: battery))
        )
    }
}

private struct PowerStatus: View {
    @ObservedObject var battery: BatteryStatusViewModel

    var body: some View {
        Text(battery.statusText)
            .font(.subheadline)
            .foregroundStyle(.white)
    }
}

private struct PowerLevel: View {
    @ObservedObject var battery: BatteryStatusViewModel

    var body: some View {
        BoringBatteryView(
            batteryWidth: 30,
            isCharging: battery.isCharging,
            isInLowPowerMode: battery.isInLowPowerMode,
            isPluggedIn: battery.isPluggedIn,
            levelBattery: battery.levelBattery,
            isForNotification: true
        )
        .frame(width: 76, alignment: .trailing)
    }
}

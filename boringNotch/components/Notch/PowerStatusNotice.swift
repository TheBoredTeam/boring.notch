//
//  PowerStatusNotice.swift
//  boringNotch
//
//  The closed-notch notice shown when the power source or charging state
//  changes: a label on one side of the notch and the battery on the other.
//

import SwiftUI

struct PowerStatusNotice: View {
    @ObservedObject var batteryModel = BatteryStatusViewModel.shared
    let notchWidth: CGFloat
    let height: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceBannerMotion

    /// Both sides hold the label and the battery stacked, one of them hidden, so
    /// they always measure the same: the black centre stays under the physical
    /// notch however long the (translated) label is, and the pill is only as
    /// wide as its content.
    var body: some View {
        HStack(spacing: 0) {
            ZStack(alignment: .leading) {
                label
                battery.hidden()
            }

            Rectangle()
                .fill(.black)
                .frame(width: max(0, notchWidth) + 10)

            ZStack(alignment: .trailing) {
                label.hidden()
                battery
            }
        }
        .frame(height: height, alignment: .center)
        .fixedSize(horizontal: true, vertical: false)
        .transition(reduceBannerMotion ? .opacity : .opacity.combined(with: .offset(y: -5)))
    }

    private var label: some View {
        Text(batteryModel.statusText)
            .font(.system(size: 14, weight: .medium))
            .foregroundStyle(.white)
            .lineLimit(1)
            .minimumScaleFactor(0.78)
            .frame(minWidth: 75, alignment: .leading)
            .padding(.leading, 12)
    }

    private var battery: some View {
        BoringBatteryView(
            batteryWidth: 26,
            isCharging: batteryModel.isCharging,
            isInLowPowerMode: batteryModel.isInLowPowerMode,
            isPluggedIn: batteryModel.isPluggedIn,
            levelBattery: batteryModel.levelBattery,
            maxCapacity: batteryModel.maxCapacity,
            timeToFullCharge: batteryModel.timeToFullCharge,
            timeToDischarge: batteryModel.timeToDischarge,
            maxAdapterWatts: batteryModel.maxAdapterWatts,
            isForNotification: true
        )
        .padding(.trailing, 12)
    }
}

//
//  BoringHeader.swift
//  boringNotch
//
//  Created by Harsh Vardhan  Goswami  on 04/08/24.
//

import Defaults
import SwiftUI

struct BoringHeader: View {
    @EnvironmentObject var vm: BoringViewModel
    @ObservedObject var batteryModel = BatteryStatusViewModel.shared
    @ObservedObject var coordinator = BoringViewCoordinator.shared
    @StateObject var tvm = ShelfStateViewModel.shared
    private var screenHasNotch: Bool {
        hasPhysicalNotch(screenUUID: vm.screenUUID ?? coordinator.selectedScreenUUID)
    }

    var body: some View {
        GeometryReader { geometry in
            let hudMaxWidth: CGFloat? = screenHasNotch
                ? max(0, (geometry.size.width - vm.closedNotchSize.width) / 2)
                : nil

            HStack(spacing: 0) {
                HStack {
                    if (!tvm.isEmpty || coordinator.alwaysShowTabs) && Defaults[.boringShelf] {
                        TabSelectionView()
                    } else if vm.notchState == .open {
                        EmptyView()
                    }
                }
                .frame(maxWidth: screenHasNotch ? .infinity : nil, alignment: .leading)
                .opacity(vm.notchState == .closed ? 0 : 1)
                .blur(radius: vm.notchState == .closed ? 20 : 0)
                .zIndex(2)

                if vm.notchState == .open {
                    if screenHasNotch {
                        Rectangle()
                            .fill(.black)
                            .frame(width: vm.closedNotchSize.width)
                            .mask {
                                NotchShape()
                            }
                    } else {
                        Spacer(minLength: 8)
                    }
                }

                HStack(spacing: 4) {
                    if vm.notchState == .open {
                        if isHUDType(coordinator.sneakPeek.type) && coordinator.sneakPeek.show && Defaults[.showOpenNotchHUD] {
                            OpenNotchHUD(
                                type: $coordinator.sneakPeek.type,
                                value: $coordinator.sneakPeek.value,
                                icon: $coordinator.sneakPeek.icon,
                                maxWidth: hudMaxWidth
                            )
                            .transition(.scale(scale: 0.8).combined(with: .opacity))
                        } else {
                            if Defaults[.showMirror] {
                                Button(action: {
                                    vm.toggleCameraPreview()
                                }) {
                                    Capsule()
                                        .fill(.black)
                                        .frame(width: 30, height: 30)
                                        .overlay {
                                            Image(systemName: "web.camera")
                                                .foregroundColor(.white)
                                                .padding()
                                                .imageScale(.medium)
                                        }
                                }
                                .buttonStyle(PlainButtonStyle())
                            }
                            if Defaults[.settingsIconInNotch] {
                                Button(action: {
                                    DispatchQueue.main.async {
                                        SettingsWindowController.shared.showWindow()
                                    }
                                    
                                }) {
                                    Capsule()
                                        .fill(.black)
                                        .frame(width: 30, height: 30)
                                        .overlay {
                                            Image(systemName: "gear")
                                                .foregroundColor(.white)
                                                .padding()
                                                .imageScale(.medium)
                                        }
                                }
                                .buttonStyle(PlainButtonStyle())
                            }
                            if Defaults[.showBatteryIndicator] {
                                BoringBatteryView(
                                    batteryWidth: 30,
                                    isCharging: batteryModel.isCharging,
                                    isInLowPowerMode: batteryModel.isInLowPowerMode,
                                    isPluggedIn: batteryModel.isPluggedIn,
                                    levelBattery: batteryModel.levelBattery,
                                    maxCapacity: batteryModel.maxCapacity,
                                    timeToFullCharge: batteryModel.timeToFullCharge,
                                    isForNotification: false
                                )
                            }
                        }
                    }
                }
                .font(.system(.headline, design: .rounded))
                .frame(maxWidth: screenHasNotch ? .infinity : nil, alignment: .trailing)
                .opacity(vm.notchState == .closed ? 0 : 1)
                .blur(radius: vm.notchState == .closed ? 20 : 0)
                .zIndex(2)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        }
        .foregroundColor(.gray)
        .environmentObject(vm)
    }

    func isHUDType(_ type: SneakContentType) -> Bool {
        switch type {
        case .volume, .brightness, .backlight, .mic:
            return true
        default:
            return false
        }
    }
}

#Preview {
    BoringHeader().environmentObject(BoringViewModel())
}

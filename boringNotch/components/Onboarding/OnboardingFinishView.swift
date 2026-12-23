//
//  OnboardingFinishView.swift
//  boringNotch
//
//  Created by Alexander on 2025-06-23.
//


import LaunchAtLogin
import SwiftUI

struct OnboardingFinishView: View {
    @State var launchesAtLogin: Bool
    let onFinish: () -> Void
    let onOpenSettings: () -> Void

    var body: some View {
        VStack(spacing: 20) {
            Spacer()

            Image(systemName: "sparkles")
                .font(.system(size: 60))
                .foregroundColor(.effectiveAccent)
                .padding()

            Text("You're All Set!")
                .font(.largeTitle)
                .fontWeight(.bold)

            Text("You can now enjoy the app. If you want to tweak things further, you can always visit the settings.")
                .font(.body)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)
            
            Spacer()
            Spacer()

            Toggle(isOn: $launchesAtLogin) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Launch at login")
                    Text("The adhan plays only while Sakina is open and your Mac is awake.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .toggleStyle(.switch)
            .padding(12)
            .background(.quaternary, in: RoundedRectangle(cornerRadius: 8))
            .padding(.horizontal, 24)

            VStack(spacing: 12) {
                Button {
                    applyLaunchAtLogin()
                    onOpenSettings()
                } label: {
                    Label("Customize in Settings", systemImage: "gear")
                        .controlSize(.large)
                }
                .controlSize(.large)

                Button("Finish") {
                    applyLaunchAtLogin()
                    onFinish()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .keyboardShortcut(.defaultAction)
            }
            .padding(24)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            VisualEffectView(material: .underWindowBackground, blendingMode: .behindWindow)
                .ignoresSafeArea()
        )
    }

    private func applyLaunchAtLogin() {
        guard LaunchAtLogin.isEnabled != launchesAtLogin else { return }
        LaunchAtLogin.isEnabled = launchesAtLogin
    }
}

#Preview {
    OnboardingFinishView(launchesAtLogin: true, onFinish: { }, onOpenSettings: { })
}

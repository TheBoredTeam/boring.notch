//
//  SystemStatsView.swift
//  boringNotch
//
//  The Stats tab: CPU and memory gauges.
//

import AppKit
import SwiftUI

struct SystemStatsView: View {
    @ObservedObject private var stats = SystemStatsManager.shared

    var body: some View {
        HStack(spacing: 24) {
            StatGauge(
                title: "CPU",
                icon: "cpu",
                fraction: stats.cpuUsage,
                detail: String(localized: "\(ProcessInfo.processInfo.activeProcessorCount) cores",
                              comment: "System stats: number of processor cores shown under the CPU gauge")
            )
            StatGauge(
                title: "Memory",
                icon: "memorychip",
                fraction: stats.memory?.fraction,
                detail: stats.memory.map {
                    let used = ByteCountFormatter.string(fromByteCount: Int64($0.used), countStyle: .memory)
                    let total = ByteCountFormatter.string(fromByteCount: Int64($0.total), countStyle: .memory)
                    return "\(used) / \(total)"
                }
            )
        }
        .fixedSize()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .onTapGesture(perform: openActivityMonitor)
        .help("Open Activity Monitor")
    }

    private func openActivityMonitor() {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.ActivityMonitor") else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }
}

private struct StatGauge: View {
    let title: LocalizedStringKey
    let icon: String
    /// nil while the first reading is still being measured.
    let fraction: Double?
    let detail: String?
    /// What the ring draws. Follows `fraction`, but only animates big moves.
    @State private var ringFraction: Double = 0

    /// Smaller changes jump instead of animating. Every animation frame lays
    /// out the whole notch window, and animating the small jitter on each
    /// half-second update cost about 12% CPU while the tab was open.
    private static let animationThreshold = 0.05

    var body: some View {
        VStack(spacing: 8) {
            ZStack {
                Circle()
                    .stroke(Color.white.opacity(0.12), lineWidth: 6)
                Circle()
                    .trim(from: 0, to: ringFraction)
                    .stroke(tint, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                VStack(spacing: 2) {
                    Image(systemName: icon)
                        .font(.system(size: 12))
                        .foregroundStyle(.gray)
                    Text(fraction.map { $0.formatted(.percent.precision(.fractionLength(0))) } ?? "–")
                        .font(.system(size: 15, weight: .semibold).monospacedDigit())
                        .contentTransition(.numericText())
                        .frame(width: 56)
                }
            }
            .frame(width: 72, height: 72)
            .onChange(of: fraction ?? 0, initial: true) { _, new in
                if abs(new - ringFraction) >= Self.animationThreshold {
                    withAnimation(.smooth(duration: 0.3)) { ringFraction = new }
                } else {
                    ringFraction = new
                }
            }

            VStack(spacing: 1) {
                Text(title)
                    .font(.system(size: 12, weight: .medium))
                Text(detail ?? " ")
                    .font(.system(size: 10).monospacedDigit())
                    .frame(width: 110)
                    .foregroundStyle(.gray)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    private var tint: Color {
        switch fraction ?? 0 {
        case ..<0.6: .effectiveAccent
        case ..<0.85: .orange
        default: .red
        }
    }
}

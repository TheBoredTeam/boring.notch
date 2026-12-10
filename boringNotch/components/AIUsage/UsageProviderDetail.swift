import SwiftUI

struct UsageProviderDetail: View {
    let reading: UsageReading
    let showOverview: () -> Void
    let openSettings: () -> Void
    @State private var showsHistory = false

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            VStack(alignment: .leading, spacing: 9) {
                HStack(spacing: 9) {
                    Button(action: showOverview) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 10, weight: .semibold))
                            .frame(width: 24, height: 24)
                            .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 7))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("All providers")
                    .help("All providers")
                    UsageProviderMark(provider: reading.provider)
                        .frame(width: 17, height: 17)
                    Text(reading.provider.title)
                        .font(.system(size: 13, weight: .semibold))
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 8)
                    if !reading.limits.isEmpty {
                        UsageFreshness(reading: reading, now: context.date)
                    }
                    Button {
                        showsHistory.toggle()
                    } label: {
                        Label(showsHistory ? "Limits" : "History", systemImage: showsHistory ? "list.bullet" : "chart.xyaxis.line")
                            .font(.system(size: 11, weight: .semibold))
                            .padding(.horizontal, 8)
                            .frame(height: 24)
                            .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 7))
                    }
                    .buttonStyle(.plain)
                }

                if showsHistory {
                    UsageHistoryView(reading: reading)
                } else if reading.limits.isEmpty {
                    unavailable
                } else {
                    ScrollView {
                        VStack(spacing: 0) {
                            ForEach(reading.limits) { limit in
                                if limit.id != reading.limits.first?.id {
                                    Rectangle().fill(.white.opacity(0.12))
                                        .frame(height: 1)
                                        .padding(.horizontal, 14)
                                        .accessibilityHidden(true)
                                }
                                quota(limit, now: context.date)
                            }
                        }
                        .background(.white.opacity(0.065), in: RoundedRectangle(cornerRadius: 12))
                    }
                    .scrollBounceBehavior(.basedOnSize)
                    .accessibilityLabel("Quota limits")
                }
            }
        }
        .padding(.horizontal, 10)
    }

    private func quota(_ limit: UsageLimit, now: Date) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(limit.title)
                    .font(.system(size: 12, weight: .medium))
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                Text(limit.value())
                    .font(.system(size: 15, weight: .semibold, design: .rounded).monospacedDigit())
                    .fixedSize()
                if let capacity = limit.capacityValue {
                    Text("of \(capacity)")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .fixedSize()
                }
            }
            if let fraction = limit.meter {
                UsageQuotaMeter(fraction: fraction)
                    .frame(height: 3)
            }
            if let date = limit.resetsAt {
                HStack(spacing: 8) {
                    if date > now {
                        Label {
                            Text("Resets in \(date, style: .relative)")
                        } icon: {
                            Image(systemName: "clock")
                        }
                    } else {
                        Label("Reset due · waiting for new quota", systemImage: "clock.badge.exclamationmark")
                            .foregroundStyle(.orange)
                    }
                    Spacer(minLength: 8)
                    Text(date.formatted(.dateTime.month(.abbreviated).day().hour().minute()))
                        .monospacedDigit()
                }
                .font(.caption2)
                .foregroundStyle(.secondary)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
    }

    private var unavailable: some View {
        HStack(spacing: 10) {
            Image(systemName: "info.circle")
                .font(.system(size: 17))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(reading.issue?.displayTitle ?? "No quota reported")
                    .font(.system(size: 12, weight: .semibold))
                Text(reading.recoveryHint ?? "Check the reader and provider setup in AI Usage settings.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            Button("AI Usage Settings", action: openSettings)
        }
        .padding(14)
        .background(.white.opacity(0.065), in: RoundedRectangle(cornerRadius: 12))
    }
}

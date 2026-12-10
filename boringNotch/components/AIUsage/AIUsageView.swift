import SwiftUI

@MainActor
struct AIUsageView: View {
    @ObservedObject private var store = AIUsageStore.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var consumer = UUID()
    @State private var selection: UsageProvider?
    let openSettings: () -> Void

    var body: some View {
        Group {
            if store.isLocked {
                EmptyView()
            } else if !store.isPaired {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Label("AI Usage", systemImage: "chart.bar.xaxis")
                            .font(.headline)
                        Text("Pair the local reader to see your remaining quota.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Open Settings", action: openSettings)
                }
                .padding(16)
            } else if let selection {
                detail(selection)
            } else {
                VStack(spacing: 9) {
                    HStack {
                        Text("AI USAGE")
                            .font(.system(size: 10, weight: .semibold, design: .monospaced))
                            .tracking(1.5)
                        Spacer()
                        if store.isChecking {
                            Text("Checking…").font(.caption2).foregroundStyle(.secondary)
                        } else if let message = store.message {
                            Text(message).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                        } else {
                            Text("Auto · 1 min").font(.caption2).foregroundStyle(.secondary)
                        }
                        Button { store.request() } label: {
                            Image(systemName: "arrow.clockwise").foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Check quota now")
                        .help("Check quota now")
                        .disabled(store.isChecking)
                    }
                    HStack(spacing: 0) {
                        ForEach(UsageProvider.allCases) { provider in
                            if provider != .devin { Divider().frame(height: 52).padding(.horizontal, 9) }
                            Button {
                                if reduceMotion { selection = provider }
                                else { withAnimation(.easeOut(duration: 0.15)) { selection = provider } }
                            } label: {
                                UsageProviderColumn(provider: provider, reading: store.snapshot?.readings.first { $0.provider == provider })
                            }
                            .buttonStyle(QuotaColumnStyle())
                            .help("Show \(provider.title) limits")
                        }
                    }
                    .background(.white.opacity(0.065), in: RoundedRectangle(cornerRadius: 11))
                }
                .padding(.horizontal, 5)
            }
        }
        .foregroundStyle(.white)
        .frame(height: 112)
        .onAppear { store.appear(consumer) }
        .onDisappear { store.disappear(consumer) }
        .accessibilityHidden(store.isLocked)
    }

    private func detail(_ provider: UsageProvider) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Button { selection = nil } label: { Image(systemName: "chevron.left") }
                    .buttonStyle(.plain)
                    .accessibilityLabel("All providers")
                Text(provider.title).font(.headline)
                Spacer()
            }
            if let reading = store.snapshot?.readings.first(where: { $0.provider == provider }) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(reading.limits) { limit in
                            HStack {
                                Text(limit.title).lineLimit(1)
                                Spacer()
                                if let date = limit.resetsAt {
                                    Text("Resets \(date.formatted(.dateTime.month().day().hour().minute()))")
                                        .foregroundStyle(.secondary)
                                }
                                Text(limit.displayValue).monospacedDigit()
                            }
                            .font(.caption)
                        }
                        if let issue = reading.issue { Text(issue.displayTitle).font(.caption).foregroundStyle(.secondary) }
                        if !reading.limits.isEmpty { UsageFreshness(reading: reading) }
                    }
                    .accessibilityElement(children: .contain)
                }
            } else {
                Text("Waiting for the reader").font(.caption).foregroundStyle(.secondary)
                Spacer()
            }
        }
        .padding(.horizontal, 10)
    }
}

private struct QuotaColumnStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(.white.opacity(configuration.isPressed ? 0.13 : hovered ? 0.075 : 0),
                        in: RoundedRectangle(cornerRadius: 9))
            .contentShape(Rectangle())
            .onHover { hovered = $0 }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: hovered)
    }
}

private struct UsageProviderColumn: View {
    let provider: UsageProvider
    let reading: UsageReading?

    private var symbol: String {
        switch provider {
        case .devin: "terminal"
        case .codex: "sparkle"
        case .copilot: "chevron.left.forwardslash.chevron.right"
        }
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            let limit = reading?.limits.first
            let stale = reading?.isStale(at: context.date) ?? false
            VStack(alignment: .leading, spacing: 4) {
                Label(provider.title, systemImage: symbol)
                    .font(.system(size: 11, weight: .semibold))
                    .lineLimit(1)
                Text(limit?.displayValue ?? "—")
                    .font(.system(size: 22, weight: .semibold, design: .rounded).monospacedDigit())
                    .contentTransition(.numericText())
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                if let meter = limit?.meter {
                    Capsule().fill(.white.opacity(0.14))
                        .overlay(alignment: .leading) {
                            GeometryReader { bounds in
                                Capsule().fill(meter < 0.15 ? Color.orange : Color.cyan.opacity(0.84))
                                    .frame(width: bounds.size.width * meter)
                            }
                        }
                        .frame(height: 3)
                        .accessibilityHidden(true)
                }
                HStack(spacing: 4) {
                    if let issue = reading?.issue { Text(issue.displayTitle) }
                    if stale { Text("Stale") }
                    else if let limit {
                        Text(limit.title)
                        if let date = limit.resetsAt { Text(date, format: .dateTime.month().day()) }
                    } else if reading?.issue == nil { Text("Waiting") }
                }
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
        }
    }
}

@MainActor
struct AIUsageSettingsView: View {
    @ObservedObject private var store = AIUsageStore.shared
    @State private var consumer = UUID()

    var body: some View {
        Form {
            Section("Quota reader") {
                Text("Start the local AI Usage reader in Terminal, then pair the Exchange folder. Boring Notch only reads quota snapshots; sign-ins stay in the provider tools.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                HStack {
                    Button(store.isPaired ? "Change Folder…" : "Pair Reader…") { store.pair() }
                    if store.isPaired { Button("Disconnect", role: .destructive) { store.disconnect() } }
                    Spacer()
                    if store.isPaired { Button("Check Now") { store.request() }.disabled(store.isChecking) }
                }
                if let message = store.message { Text(message).font(.caption).foregroundStyle(.secondary) }
            }
            if let snapshot = store.snapshot, !store.isLocked {
                ForEach(snapshot.readings) { reading in
                    Section(reading.provider.title) {
                        if let issue = reading.issue { Text(issue.displayTitle) }
                        ForEach(reading.limits) { limit in
                            LabeledContent(limit.title, value: limit.displayValue)
                        }
                        if !reading.limits.isEmpty { UsageFreshness(reading: reading) }
                    }
                }
            }
        }
        .formStyle(.grouped)
        .background(UsageSettingsVisibility { visible in
            if visible { store.appear(consumer) }
            else { store.disappear(consumer) }
        })
        .onDisappear { store.disappear(consumer) }
    }
}

private struct UsageFreshness: View {
    let reading: UsageReading

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            HStack {
                if reading.isStale(at: context.date) { Text("Stale") }
                Text("Last data \(reading.checkedAt, style: .relative) ago")
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
        }
    }
}

private extension UsageLimit {
    var displayValue: String {
        if unit == .unlimited { return "Unlimited" }
        guard let remaining, remaining.isFinite else { return "—" }
        if remaining > 0, remaining < 0.1, unit == .percent { return "<0.1% left" }
        if remaining > 0, remaining < 0.1, unit == .credits { return "<0.1 credits" }
        if remaining > 0, remaining < 0.01, unit == .dollars { return "<$0.01" }
        let number = remaining.formatted(.number.precision(.fractionLength(0...1)))
        switch unit {
        case .percent: return "\(number)% left"
        case .credits: return "\(number) credits"
        case .dollars: return remaining.formatted(.currency(code: "USD"))
        case .unlimited: return "Unlimited"
        }
    }
}

private extension UsageReading.Issue {
    var displayTitle: String {
        switch self {
        case .signIn: "Sign-in needed"
        case .toolMissing: "Tool not installed"
        case .rejected: "Access rejected"
        case .unavailable: "Temporarily unavailable"
        case .unsupported: "No supported quota"
        }
    }
}

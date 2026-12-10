import SwiftUI

@MainActor
struct AIUsageView: View {
    @ObservedObject private var store = AIUsageStore.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var consumer = UUID()
    @State private var selection: UsageProvider?
    let openSettings: () -> Void

    var body: some View {
        let readings = store.snapshot?.providerReadings ?? []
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
            } else if let selection, let reading = readings.first(where: { $0.provider == selection }) {
                detail(reading)
            } else {
                overview(readings.filter(\.isDetected))
            }
        }
        .foregroundStyle(.white)
        .frame(maxHeight: .infinity, alignment: .top)
        .onAppear { store.appear(consumer) }
        .onDisappear { store.disappear(consumer) }
        .accessibilityHidden(store.isLocked)
    }

    private func overview(_ readings: [UsageReading]) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 8) {
                Text("AI Usage")
                    .font(.system(size: 13, weight: .semibold))
                Spacer()
                if store.isChecking {
                    Text("Checking providers…")
                } else if let message = store.message {
                    Text(message).lineLimit(1)
                } else if !readings.isEmpty {
                    Text("\(readings.count) detected")
                }
                Button { store.request() } label: {
                    Image(systemName: "arrow.clockwise")
                        .frame(width: 22, height: 22)
                        .background(.white.opacity(0.08), in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Check quota now")
                .help("Check quota now")
                .disabled(store.isChecking || store.snapshot == nil)
            }
            .font(.caption2)
            .foregroundStyle(.white.opacity(0.78))
            if readings.isEmpty {
                HStack(spacing: 9) {
                    Image(systemName: "bolt.horizontal.circle")
                        .font(.system(size: 20))
                        .foregroundStyle(.cyan)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(store.isChecking ? "Looking for supported providers" : "No providers detected")
                            .font(.subheadline.weight(.semibold))
                        Text("Check setup or sign-in in AI Usage Settings.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Settings", action: openSettings)
                }
                .padding(11)
                .background(.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 12))
            } else {
                ScrollView {
                    UsageProviderGrid(readings: readings) { provider in
                        if reduceMotion { selection = provider }
                        else { withAnimation(.smooth(duration: 0.15)) { selection = provider } }
                    }
                }
                .scrollBounceBehavior(.basedOnSize)
            }
        }
        .padding(.horizontal, 10)
    }

    private func detail(_ reading: UsageReading) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Button { selection = nil } label: { Image(systemName: "chevron.left") }
                    .buttonStyle(.plain)
                    .accessibilityLabel("All providers")
                UsageProviderMark(provider: reading.provider)
                    .frame(width: 16, height: 16)
                Text(reading.provider.title).font(.headline)
                Spacer()
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(reading.limits) { limit in
                        HStack(alignment: .top, spacing: 12) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(limit.title)
                                    .fixedSize(horizontal: false, vertical: true)
                                if let date = limit.resetsAt {
                                    Text("Resets \(date.formatted(.dateTime.month().day().hour().minute()))")
                                        .foregroundStyle(.secondary)
                                }
                            }
                            Spacer(minLength: 6)
                            Text(limit.value()).monospacedDigit().fixedSize()
                        }
                        .font(.caption)
                    }
                    if let issue = reading.issue { Text(issue.displayTitle).font(.caption).foregroundStyle(.secondary) }
                    if !reading.limits.isEmpty { UsageFreshness(reading: reading) }
                }
                .accessibilityElement(children: .contain)
            }
        }
        .padding(.horizontal, 10)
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
                ForEach(snapshot.providerReadings) { reading in
                    Section {
                        if let issue = reading.issue { Text(issue.displayTitle) }
                        ForEach(reading.limits) { limit in
                            LabeledContent(limit.title, value: limit.value())
                        }
                        if !reading.limits.isEmpty { UsageFreshness(reading: reading) }
                        if reading.issue != nil, let hint = reading.provider.setupHint {
                            Text(hint).font(.caption).foregroundStyle(.secondary)
                        }
                    } header: {
                        HStack(spacing: 6) {
                            UsageProviderMark(provider: reading.provider)
                                .frame(width: 13, height: 13)
                            Text(reading.provider.title)
                        }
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
                if reading.provider == .claude {
                    Text("Last reporting session · \(reading.checkedAt, style: .relative) ago")
                } else {
                    Text("Last data \(reading.checkedAt, style: .relative) ago")
                }
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
        }
    }
}

extension UsageLimit {
    func value() -> String {
        guard let remaining, remaining.isFinite else {
            return unit == .unlimited ? "Unlimited" : "—"
        }
        switch unit {
        case .dollars, .currency:
            let format = FloatingPointFormatStyle<Double>.Currency(code: currencyCode ?? "USD")
            return remaining > 0 && remaining < 0.01 ? "<\(0.01.formatted(format))" : remaining.formatted(format)
        case .percent:
            if remaining > 0 && remaining < 0.1 { return "<0.1% left" }
            let number = remaining.formatted(.number.precision(.fractionLength(0...1)))
            return "\(number)% left"
        case .credits, .requests:
            let format = FloatingPointFormatStyle<Double>.number.precision(.fractionLength(0...1))
            let number = remaining > 0 && remaining < 0.1 ? "<0.1"
                : remaining.formatted(format)
            return unit == .requests ? "\(number) left" : "\(number) credits"
        case .unlimited:
            return "Unlimited"
        }
    }
}

extension UsageReading.Issue {
    var displayTitle: String {
        switch self {
        case .signIn: "Sign-in needed"
        case .toolMissing: "Tool not installed"
        case .rejected: "Access rejected"
        case .unavailable: "Temporarily unavailable"
        case .unsupported: "No supported quota"
        case .notConfigured: "Not configured"
        case .awaitingData: "Waiting for quota"
        case .awaitingGatewayData: "No gateway quota yet"
        }
    }
}

private extension UsageProvider {
    var setupHint: String? {
        switch self {
        case .claude: "Connect the Claude Code status line. Values come from the last reporting session."
        case .openRouter: "Start the reader with an OpenRouter API key in its environment."
        case .deepSeek: "Start the reader with a DeepSeek API key in its environment."
        default: nil
        }
    }
}

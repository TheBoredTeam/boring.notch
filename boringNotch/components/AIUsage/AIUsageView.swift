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
            } else if let provider = selection, let reading = readings.first(where: { $0.provider == provider }) {
                UsageProviderDetail(reading: reading, showOverview: { selection = nil }, openSettings: openSettings)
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
}

@MainActor
struct AIUsageSettingsView: View {
    @ObservedObject private var store = AIUsageStore.shared
    @State private var consumer = UUID()
    @State private var confirmClearHistory = false

    var body: some View {
        Form {
            Section("Quota reader") {
                Text("Start the local AI Usage reader at login or in Terminal, then pair its Exchange folder. Boring Notch only reads quota snapshots; sign-ins stay in the provider tools.")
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
            Section("History on this Mac") {
                Toggle("Record quota history", isOn: Binding(get: { store.isRecordingQuotaHistory }, set: store.setQuotaHistoryRecording))
                Text("Shows up to seven days of quota readings from checks made while AI Usage is open. No extra polling or transcript access.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Button("Clear Quota History…", role: .destructive) { confirmClearHistory = true }
                if let message = store.quotaHistoryMessage {
                    Text(message).font(.caption).foregroundStyle(.secondary)
                }
            }
            if let snapshot = store.snapshot, !store.isLocked {
                ForEach(snapshot.providerReadings) { reading in
                    Section {
                        if let issue = reading.issue { Text(issue.displayTitle) }
                        ForEach(reading.limits) { limit in
                            LabeledContent(limit.title, value: limit.value())
                        }
                        if !reading.limits.isEmpty {
                            TimelineView(.periodic(from: .now, by: 60)) { context in
                                UsageFreshness(reading: reading, now: context.date)
                            }
                        }
                        if let hint = reading.recoveryHint {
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
        .alert("Clear recorded quota history?", isPresented: $confirmClearHistory) {
            Button("Clear History", role: .destructive) { store.clearQuotaHistory() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This only removes samples stored by Boring Notch on this Mac. It doesn’t change provider-reported token totals.")
        }
        .background(UsageSettingsVisibility { visible in
            if visible { store.appear(consumer) }
            else { store.disappear(consumer) }
        })
        .onDisappear { store.disappear(consumer) }
    }
}

struct UsageFreshness: View {
    let reading: UsageReading
    let now: Date

    var body: some View {
        HStack(spacing: 8) {
            if reading.isStale(at: now) {
                Label("Stale data", systemImage: "clock.badge.exclamationmark")
                    .foregroundStyle(.orange)
            }
            if reading.provider == .claude {
                Text("Last reporting session · \(reading.checkedAt, style: .relative) ago")
            } else {
                Text("Last checked \(reading.checkedAt, style: .relative) ago")
            }
        }
        .font(.caption2)
        .foregroundStyle(.secondary)
    }
}

extension UsageLimit {
    func value() -> String {
        guard let remaining, remaining.isFinite else {
            return unit == .unlimited ? "Unlimited" : "—"
        }
        let amount = formattedAmount(remaining)
        return unit == .percent || unit == .requests ? "\(amount) left" : amount
    }

    var capacityValue: String? {
        guard unit != .percent, unit != .unlimited,
              let limit, limit.isFinite, limit > 0 else { return nil }
        return formattedAmount(limit)
    }

    private func formattedAmount(_ amount: Double) -> String {
        switch unit {
        case .dollars, .currency:
            let format = FloatingPointFormatStyle<Double>.Currency(code: currencyCode ?? "USD")
            return amount > 0 && amount < 0.01 ? "<\(0.01.formatted(format))" : amount.formatted(format)
        case .percent, .credits, .requests:
            let format = FloatingPointFormatStyle<Double>.number.precision(.fractionLength(0...1))
            let number = amount > 0 && amount < 0.1 ? "<0.1" : amount.formatted(format)
            if unit == .percent { return "\(number)%" }
            return "\(number) \(unit == .credits ? "credits" : "requests")"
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

extension UsageReading {
    var recoveryHint: String? {
        switch issue {
        case .signIn:
            switch provider {
            case .devin: "Sign in to the Devin CLI and start the reader with --devin-credentials."
            case .codex: "Sign in with ChatGPT in the Codex CLI, then check quota again."
            default: "Sign in to \(provider.title) in its official CLI, then check quota again."
            }
        case .toolMissing:
            "Install the \(provider.title) CLI and make it available on the reader’s PATH."
        case .rejected:
            "Check this provider’s sign-in or API key, then try again."
        case .unavailable:
            "Try another check. If it still fails, check the provider and local reader."
        case .unsupported:
            "Check the provider’s dashboard for quota that isn’t available here."
        case .notConfigured:
            switch provider {
            case .openRouter: "Start the reader with OPENROUTER_API_KEY in its environment."
            case .deepSeek: "Start the reader with DEEPSEEK_API_KEY in its environment."
            default: nil
            }
        case .awaitingData:
            "Run a Claude Code session with its status line enabled to report quota."
        case .awaitingGatewayData:
            "Run a gateway session with a spend cap and the Claude Code status line enabled."
        case nil:
            nil
        }
    }
}

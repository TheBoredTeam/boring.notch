import SwiftUI

@MainActor
struct UsageHistoryView: View {
    private enum Mode: Hashable { case quota, tokens }

    private struct Query: Hashable {
        let mode: Mode
        let hours: Int
        let bucket: QuotaHistorySeries.ID?
        let revision: Int
    }

    private struct QuotaData {
        let available: [QuotaHistorySeries]
        let selected: QuotaHistorySeries?
        let trace: QuotaTrace
        let range: ClosedRange<Date>
    }

    let reading: UsageReading
    @ObservedObject private var store = AIUsageStore.shared
    @State private var mode: Mode
    @State private var quotaHours = 24
    @State private var tokenPeriod = 30
    @State private var bucket: QuotaHistorySeries.ID?
    @State private var quota: QuotaData?
    @State private var quotaLoadFailed = false
    @State private var tokenConsumer = UUID()

    init(reading: UsageReading) {
        self.reading = reading
        _mode = State(initialValue: reading.provider == .codex ? .tokens : .quota)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            controls
            if mode == .tokens {
                tokenHistory
                    .onAppear { store.codexTokensAppear(tokenConsumer) }
                    .onDisappear { store.codexTokensDisappear(tokenConsumer) }
            } else {
                quotaHistory
            }
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 8)
        .background(.white.opacity(0.065), in: RoundedRectangle(cornerRadius: 12))
        .task(id: Query(mode: mode, hours: quotaHours, bucket: bucket, revision: store.quotaHistoryRevision)) {
            if mode == .quota { await loadQuota() }
        }
    }

    private var controls: some View {
        HStack(spacing: 8) {
            if reading.provider == .codex {
                Picker("History type", selection: $mode) {
                    Text("Quota").tag(Mode.quota)
                    Text("Tokens").tag(Mode.tokens)
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .frame(width: 128)
            } else {
                Text("Quota history")
                    .font(.system(size: 11, weight: .semibold))
            }

            if mode == .quota, let quota, quota.available.count > 1 {
                Menu {
                    ForEach(quota.available) { series in
                        Button(series.title) { bucket = series.id }
                    }
                } label: {
                    Text(quota.selected?.title ?? "Quota window")
                        .lineLimit(1)
                }
                .menuStyle(.borderlessButton)
                .frame(maxWidth: 180)
                .help(quota.selected?.title ?? "Choose a quota window")
                .accessibilityLabel("Quota window")
            }

            Spacer(minLength: 4)
            if mode == .quota {
                if quota?.trace.resets.isEmpty == false {
                    Label("Reported reset", systemImage: "line.diagonal")
                        .font(.system(size: 9))
                        .foregroundStyle(.orange.opacity(0.85))
                        .lineLimit(1)
                }
                Picker("Quota history range", selection: $quotaHours) {
                    Text("24h").tag(24)
                    Text("7d").tag(168)
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .frame(width: 86)
            } else {
                Picker("Token history range", selection: $tokenPeriod) {
                    Text("7d").tag(7)
                    Text("30d").tag(30)
                    Text("90d").tag(90)
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .frame(width: 114)
            }
        }
        .controlSize(.small)
        .font(.caption)
    }

    @ViewBuilder
    private var quotaHistory: some View {
        if let quota, let selected = quota.selected, quota.trace.latest != nil {
            QuotaTimelineChart(series: selected, trace: quota.trace, range: quota.range)
                .id(selected.id)
        } else if quotaLoadFailed {
            emptyState("Couldn’t read quota history", subtitle: "Check AI Usage settings for local history controls.")
        } else if !store.isRecordingQuotaHistory {
            HStack {
                emptyState("Record quota history", subtitle: "Keep seven days on this Mac. No extra polling.")
                Button("Start Recording") { store.setQuotaHistoryRecording(true) }
                    .controlSize(.small)
            }
        } else {
            emptyState("No readings in this range", subtitle: "New samples appear after quota checks while AI Usage is open.")
        }
    }

    @ViewBuilder
    private var tokenHistory: some View {
        if let days = store.snapshot?.codexTokenDays, let latest = days.last?.day {
            let start = latest.addingTimeInterval(-Double(tokenPeriod - 1) * 86_400)
            DailyTokenChart(days: Array(days.drop(while: { $0.day < start })),
                            range: start...latest.addingTimeInterval(86_400), period: tokenPeriod)
        } else if reading.issue == .signIn {
            emptyState("Sign in to Codex", subtitle: "Daily token totals are available with a supported ChatGPT sign-in.")
        } else if store.snapshot?.codexTokenDays != nil {
            emptyState("No daily totals reported", subtitle: "Codex did not return token history for this check.")
        } else {
            emptyState(store.isChecking ? "Checking Codex…" : "Waiting for token history",
                       subtitle: "Daily totals load on the next reader check while Tokens is open.")
        }
    }

    private func emptyState(_ title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
            Text(subtitle)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, minHeight: 99, alignment: .leading)
    }

    private func loadQuota() async {
        let now = Date.now
        let interval = Double(quotaHours) * 3_600
        let since = now.addingTimeInterval(-interval)
        do {
            let available = try await store.quotaHistory.series(for: reading.provider, since: since, now: now)
            let selected = available.first { $0.id == bucket }
                ?? available.first { $0.id.bucket == reading.overview.limit?.id }
                ?? available.first
            let points: [QuotaHistoryPoint]
            if let selected {
                points = try await store.quotaHistory.points(for: reading.provider, series: selected.id, since: since)
            } else {
                points = []
            }
            guard !Task.isCancelled else { return }
            quota = QuotaData(available: available, selected: selected,
                              trace: QuotaTrace(points: points, interval: interval), range: since...now)
            quotaLoadFailed = false
        } catch {
            guard !Task.isCancelled else { return }
            quota = nil
            quotaLoadFailed = true
        }
    }
}

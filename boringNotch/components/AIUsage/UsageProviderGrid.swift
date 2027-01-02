import SwiftUI

struct UsageProviderMark: View {
    let provider: UsageProvider

    var body: some View {
        Image("usage-\(provider.rawValue)")
            .resizable()
            .scaledToFit()
            .foregroundStyle(.primary)
            .accessibilityHidden(true)
    }
}

struct UsageProviderGrid: View {
    let readings: [UsageReading]
    let select: (UsageProvider) -> Void

    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let twoRows = readings.count > 3
        let split = twoRows ? (readings.count + 1) / 2 : readings.count
        TimelineView(.periodic(from: .now, by: 30)) { context in
            VStack(spacing: 0) {
                row(readings[..<split], now: context.date)
                if twoRows {
                    Rectangle().fill(.white.opacity(0.12))
                        .frame(height: 1)
                        .padding(.horizontal, 12)
                        .accessibilityHidden(true)
                    row(readings[split...], now: context.date)
                }
            }
            .padding(.vertical, 3)
            .background(.white.opacity(contrast == .increased ? 0.13 : 0.065), in: RoundedRectangle(cornerRadius: 12))
            .clipShape(RoundedRectangle(cornerRadius: 12))
        }
    }

    private func row(_ readings: ArraySlice<UsageReading>, now: Date) -> some View {
        HStack(spacing: 0) {
            ForEach(readings) { reading in
                Button { select(reading.provider) } label: {
                    UsageProviderTile(reading: reading, now: now)
                }
                .buttonStyle(UsageTileStyle())
                .help("Show \(reading.provider.title) limits")
                if reading.id != readings.last?.id {
                    Rectangle().fill(.white.opacity(0.12))
                        .frame(width: 1, height: 28)
                        .accessibilityHidden(true)
                }
            }
        }
    }
}

private struct UsageProviderTile: View {
    let reading: UsageReading
    let now: Date

    var body: some View {
        let (limit, fraction, stale) = reading.liveOverview(at: now)
        let format = FloatingPointFormatStyle<Double>.Percent().precision(.fractionLength(0...1))
        let percentage = fraction.map { $0 > 0 && $0 < 0.001 ? "<\(0.001.formatted(format))" : $0.formatted(format) }
        let fromClaudeSession = reading.provider == .claude && limit != nil
        let subtitle = stale && limit == nil ? "No fresh reading" : Self.subtitle(for: limit, issue: reading.issue, hasPercentage: fraction != nil)
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 8) {
                UsageProviderMark(provider: reading.provider)
                    .frame(width: 16, height: 16)
                Text(reading.provider.title)
                    .font(.system(size: 12, weight: .semibold))
                    .fixedSize(horizontal: false, vertical: true)
                if stale {
                    Image(systemName: "clock.badge.exclamationmark")
                        .font(.system(size: 10))
                        .foregroundStyle(.orange)
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.43))
            }

            HStack(alignment: .lastTextBaseline, spacing: 8) {
                Text(fromClaudeSession ? "\(subtitle) · Last session" : subtitle)
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.73))
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let percentage {
                    Text(percentage)
                        .font(.system(size: 20, weight: .semibold, design: .rounded).monospacedDigit())
                        .fixedSize()
                }
            }
            .frame(minHeight: 23, alignment: .leading)
            if let fraction {
                UsageQuotaMeter(fraction: fraction)
                    .frame(height: 2)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 14)
        .padding(.vertical, 7)
        .frame(minWidth: 0, maxWidth: .infinity, minHeight: 64, alignment: .topLeading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(reading.provider.title)
        .accessibilityValue([percentage, subtitle, fromClaudeSession ? "Last reporting session" : nil, stale ? "Stale data" : nil]
            .compactMap { $0 }.joined(separator: ", "))
    }

    private static func subtitle(for limit: UsageLimit?, issue: UsageReading.Issue?, hasPercentage: Bool) -> String {
        guard let limit else { return issue?.displayTitle ?? "No quota reported" }
        if hasPercentage || limit.unit == .currency { return limit.title }
        if limit.unit == .unlimited { return "\(limit.title) · Unlimited" }
        return "\(limit.title) · No percentage available"
    }
}

private struct UsageTileStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(.white.opacity(configuration.isPressed ? 0.12 : hovered ? 0.065 : 0))
            .onHover { hovered = $0 }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: hovered)
    }
}

struct UsageQuotaMeter: View {
    let fraction: Double

    var body: some View {
        Capsule().fill(.white.opacity(0.14))
            .overlay(alignment: .leading) {
                Capsule().fill(fraction < 0.15 ? Color.orange : Color.cyan.opacity(0.73))
                    .scaleEffect(x: fraction, anchor: .leading)
            }
            .accessibilityHidden(true)
    }
}

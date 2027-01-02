import Charts
import SwiftUI

struct QuotaTrace {
    let segments: [[QuotaHistoryPoint]]
    let resets: [Date]
    let plotRange: ClosedRange<Date>?

    var latest: QuotaHistoryPoint? { segments.last?.last }

    init(points: [QuotaHistoryPoint]) {
        let range: ClosedRange<Date>?
        if let first = points.first?.observedAt, let last = points.last?.observedAt, first < last {
            range = first...last
        } else {
            range = nil
        }
        var segments: [[QuotaHistoryPoint]] = []
        var resets: [Date] = []
        var segment: [QuotaHistoryPoint] = []
        var previous: QuotaHistoryPoint?
        let stride = range.map { $0.upperBound.timeIntervalSince($0.lowerBound) / 240 } ?? 0
        for point in points {
            if let previous {
                let reset = previous.resetsAt.flatMap { date in
                    date > previous.observedAt && date <= point.observedAt ? date : nil
                }
                if reset != nil || point.observedAt.timeIntervalSince(previous.observedAt) > UsageFiles.refreshInterval * 2 {
                    if segment.last != previous { segment.append(previous) }
                    segments.append(segment)
                    segment = []
                    if let reset { resets.append(reset) }
                }
            }
            if segment.last.map({ point.observedAt.timeIntervalSince($0.observedAt) >= stride }) ?? true {
                segment.append(point)
            }
            previous = point
        }
        if let previous {
            if segment.last != previous { segment.append(previous) }
            segments.append(segment)
        }
        self.segments = segments
        self.resets = resets
        plotRange = range
    }

    func nearest(to date: Date) -> QuotaHistoryPoint? {
        segments.lazy.flatMap { $0 }.min {
            abs($0.observedAt.timeIntervalSince(date)) < abs($1.observedAt.timeIntervalSince(date))
        }
    }
}

struct QuotaTimelineChart: View {
    let series: QuotaHistorySeries
    let trace: QuotaTrace
    @State private var selectedDate: Date?

    private let tint = Color(red: 0.24, green: 0.82, blue: 0.87)

    var body: some View {
        if let latest = trace.latest {
            let selected = selectedDate.flatMap(trace.nearest(to:))
            let point = selected ?? latest
            HStack(spacing: 14) {
                HistoryReadout(
                    label: series.title,
                    value: amount(point.value, compact: selected == nil),
                    caption: point.observedAt.formatted(.dateTime.month(.abbreviated).day().hour().minute()),
                    tint: tint
                )
                if let range = trace.plotRange {
                    timeline(in: range, highlighted: point, isHovering: selected != nil)
                } else {
                    singleReading
                }
            }
            .frame(height: 99)
        }
    }

    private var singleReading: some View {
        HStack(spacing: 11) {
            Image(systemName: "chart.line.uptrend.xyaxis")
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(tint)
                .frame(width: 34, height: 34)
                .background(tint.opacity(0.11), in: RoundedRectangle(cornerRadius: 8))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text("One recorded check")
                    .font(.system(size: 11, weight: .semibold))
                Text("A trend appears as more checks are recorded.")
                    .font(.system(size: 10))
                    .foregroundStyle(.white.opacity(0.66))
            }
            .accessibilityElement(children: .combine)
        }
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(.white.opacity(0.035), in: RoundedRectangle(cornerRadius: 7))
    }

    private func timeline(in range: ClosedRange<Date>, highlighted: QuotaHistoryPoint, isHovering: Bool) -> some View {
        let lower = range.lowerBound
        let upper = range.upperBound
        let duration = upper.timeIntervalSince(lower)
        let ticks = duration < 300 ? [lower, upper] : [lower, lower.addingTimeInterval(duration / 2), upper]
        let format = axisFormat(for: range, duration: duration)
        let fill = LinearGradient(colors: [tint.opacity(0.23), tint.opacity(0.02)], startPoint: .top, endPoint: .bottom)
        return Chart {
            ForEach(trace.segments.indices, id: \.self) { index in
                let points = trace.segments[index]
                ForEach(points) { point in
                    if points.count > 1 {
                        AreaMark(x: .value("Check time", point.observedAt), yStart: .value("Baseline", 0.0),
                                 yEnd: .value("Remaining", point.value), series: .value("Reporting window", index))
                            .foregroundStyle(fill)
                        LineMark(x: .value("Check time", point.observedAt), y: .value("Remaining", point.value),
                                 series: .value("Reporting window", index))
                            .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round))
                            .foregroundStyle(tint)
                    } else if point.id != highlighted.id {
                        PointMark(x: .value("Check time", point.observedAt), y: .value("Remaining", point.value))
                            .foregroundStyle(tint)
                            .symbolSize(22)
                    }
                }
            }
            ForEach(trace.resets, id: \.self) { reset in
                RuleMark(x: .value("Reported reset", reset))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                    .foregroundStyle(.orange.opacity(0.7))
            }
            if isHovering {
                RuleMark(x: .value("Selected check", highlighted.observedAt))
                    .foregroundStyle(tint.opacity(0.36))
                    .zIndex(-1)
            }
            PointMark(x: .value("Check time", highlighted.observedAt), y: .value("Remaining", highlighted.value))
                .foregroundStyle(isHovering ? .white : tint)
                .symbolSize(32)
        }
        .chartXScale(domain: range, range: .plotDimension(padding: 6))
        .chartYScale(domain: yDomain, range: .plotDimension(padding: 3))
        .onHistoryHover { date in
            let point = date.flatMap(trace.nearest(to:))
            if selectedDate != point?.observedAt { selectedDate = point?.observedAt }
        }
        .chartXAxis {
            AxisMarks(values: ticks) { axis in
                let anchor: UnitPoint = axis.index == 0 ? .topLeading : axis.index == axis.count - 1 ? .topTrailing : .top
                AxisValueLabel(anchor: anchor) {
                    if let date = axis.as(Date.self) {
                        Text(date.formatted(format))
                            .font(.system(size: 9))
                            .foregroundStyle(.white.opacity(0.65))
                    }
                }
            }
        }
        .chartYAxis {
            AxisMarks(values: .automatic(desiredCount: 3)) { axis in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 1)).foregroundStyle(.white.opacity(0.08))
                AxisValueLabel {
                    if let number = axis.as(Double.self) {
                        Text(amount(number, compact: true))
                            .font(.system(size: 9))
                            .foregroundStyle(.white.opacity(0.65))
                    }
                }
            }
        }
        .chartPlotStyle { $0.background(.white.opacity(0.035), in: RoundedRectangle(cornerRadius: 7)) }
        .accessibilityLabel("Recorded quota over time")
    }

    private func axisFormat(for range: ClosedRange<Date>, duration: TimeInterval) -> Date.FormatStyle {
        if duration < 180 { return .dateTime.hour().minute().second() }
        if Calendar.current.isDate(range.lowerBound, inSameDayAs: range.upperBound) { return .dateTime.hour().minute() }
        if duration < 2 * 86_400 { return .dateTime.month(.abbreviated).day().hour().minute() }
        return .dateTime.month(.abbreviated).day()
    }

    private var yDomain: ClosedRange<Double> {
        if series.isPercentage { return 0...1 }
        let values = trace.segments.lazy.flatMap { $0 }.map(\.value)
        let low = min(values.min() ?? 0, 0)
        let high = max(values.max() ?? 0, 0)
        return low...(high == low ? high + 1 : high)
    }

    private func amount(_ value: Double, compact: Bool) -> String {
        if series.isPercentage { return value.formatted(.percent.precision(.fractionLength(compact ? 0 : 1))) }
        if !compact, series.id.scale != "credits", series.id.scale != "requests" {
            return value.formatted(.currency(code: series.id.scale))
        }
        let format = FloatingPointFormatStyle<Double>.number.precision(.fractionLength(0...1))
        if compact { return value.formatted(format.notation(.compactName)) }
        return "\(value.formatted(format)) \(series.id.scale)"
    }
}

struct DailyTokenChart: View {
    let days: [CodexTokenDay]
    let range: ClosedRange<Date>
    let period: Int
    @State private var selectedDate: Date?

    private let tint = Color(red: 0.61, green: 0.68, blue: 1)
    private static let utcDay: Date.FormatStyle = {
        var format = Date.FormatStyle().month(.abbreviated).day()
        format.timeZone = .gmt
        return format
    }()

    var body: some View {
        let selected = selectedDate.flatMap(bucket(at:))
        let total = days.reduce(0.0) { $0 + Double($1.tokens) }
        HStack(spacing: 14) {
            HistoryReadout(
                label: selected == nil ? "Tokens · \(period) days" : "Tokens · UTC",
                value: selected?.tokens.formatted() ?? total.formatted(.number.notation(.compactName).precision(.fractionLength(0...1))),
                caption: selected?.day.formatted(Self.utcDay) ?? days.last.map { "Through \($0.day.formatted(Self.utcDay)) · UTC" } ?? "",
                tint: tint
            )
            Chart(days) { bucket in
                BarMark(x: .value("UTC day", bucket.day, unit: .day), y: .value("Tokens", bucket.tokens), width: .ratio(0.72))
                    .cornerRadius(2.5)
                    .foregroundStyle(LinearGradient(
                        colors: [tint.opacity(selected == nil || selected == bucket ? 1 : 0.42), tint.opacity(0.38)],
                        startPoint: .top, endPoint: .bottom
                    ))
            }
            .chartXScale(domain: range)
            .onHistoryHover { date in
                let day = date.flatMap(bucket(at:))?.day
                if selectedDate != day { selectedDate = day }
            }
            .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: 4)) { axis in
                    AxisValueLabel {
                        if let day = axis.as(Date.self) {
                            Text(day.formatted(Self.utcDay))
                                .font(.system(size: 9))
                                .foregroundStyle(.white.opacity(0.65))
                        }
                    }
                }
            }
            .chartYAxis {
                AxisMarks(values: .automatic(desiredCount: 3)) { axis in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 1)).foregroundStyle(.white.opacity(0.08))
                    AxisValueLabel {
                        if let value = axis.as(Int.self) {
                            Text(value.formatted(.number.notation(.compactName)))
                                .font(.system(size: 9))
                                .foregroundStyle(.white.opacity(0.65))
                        }
                    }
                }
            }
            .chartPlotStyle { $0.background(.white.opacity(0.035), in: RoundedRectangle(cornerRadius: 7)) }
            .environment(\.timeZone, .gmt)
            .accessibilityLabel("Daily token totals reported by Codex")
        }
        .frame(height: 99)
    }

    private func bucket(at date: Date) -> CodexTokenDay? {
        days.first { date >= $0.day && date < $0.day.addingTimeInterval(86_400) }
    }
}

private struct HistoryReadout: View {
    let label: String
    let value: String
    let caption: String
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(label)
                .font(.system(size: 9, weight: .semibold))
                .tracking(0.8)
                .textCase(.uppercase)
                .foregroundStyle(tint)
                .lineLimit(2)
            Text(value)
                .font(.system(size: 25, weight: .semibold, design: .rounded).monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .contentTransition(.numericText())
            Text(caption)
                .font(.system(size: 10))
                .foregroundStyle(.white.opacity(0.66))
                .lineLimit(2)
        }
        .frame(width: 133, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

private extension View {
    func onHistoryHover(_ select: @escaping (Date?) -> Void) -> some View {
        chartOverlay { proxy in
            GeometryReader { geometry in
                Color.clear
                    .contentShape(Rectangle())
                    .onContinuousHover { phase in
                        guard case .active(let location) = phase,
                              let frame = proxy.plotFrame.map({ geometry[$0] }),
                              frame.contains(location) else {
                            select(nil)
                            return
                        }
                        select(proxy.value(atX: location.x - frame.minX, as: Date.self))
                    }
                    .accessibilityHidden(true)
            }
        }
    }
}

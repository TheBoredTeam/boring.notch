import SakinaKit
import SwiftUI

struct AdhanSneakView: View {
    @EnvironmentObject private var vm: BoringViewModel
    let alert: PrayerAlert

    var body: some View {
        HStack(spacing: 0) {
            AdhanAlertLabel(alert: alert)
                .frame(width: Self.wing(for: alert), alignment: .leading)
            Color.black
                .frame(width: Self.gap(on: vm))
            HStack(spacing: 0) {
                if case .adhan = alert {
                    AdhanLevelMeter()
                }
                Spacer(minLength: 0)
                AdhanDismissButton(alert: alert)
            }
            .frame(width: Self.wing(for: alert))
        }
        .frame(height: vm.closedNotchSize.height)
        .expiresWithoutSound(alert)
    }

    static func width(for alert: PrayerAlert, on vm: BoringViewModel) -> CGFloat {
        2 * wing(for: alert) + gap(on: vm)
    }

    private static func wing(for alert: PrayerAlert) -> CGFloat {
        switch alert {
        case .adhan, .silent: 130
        case .lateNotice: 150
        }
    }

    private static func gap(on vm: BoringViewModel) -> CGFloat {
        let screen = vm.screenUUID.flatMap { NSScreen.screen(withUUID: $0) } ?? .main
        return screen?.safeAreaInsets.top ?? 0 > 0 ? vm.closedNotchSize.width : 40
    }
}

struct AdhanHeaderView: View {
    let alert: PrayerAlert

    var body: some View {
        HStack(spacing: 8) {
            AdhanAlertLabel(alert: alert)
            AdhanDismissButton(alert: alert)
        }
        .expiresWithoutSound(alert)
    }
}

private struct AdhanAlertLabel: View {
    let alert: PrayerAlert

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: "moon.fill")
                .foregroundStyle(isLate ? Color.prayerSecondary : Color.prayerGold)
            if isLate {
                Text("Missed \(alert.event.prayer.title) · \(time)")
                    .foregroundStyle(.white)
            } else {
                Text(alert.event.prayer.title)
                    .fontWeight(.bold)
                    .foregroundStyle(.white)
                Text(time)
                    .foregroundStyle(Color.prayerSecondary)
            }
        }
        .font(.system(size: 12))
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .accessibilityElement(children: .combine)
    }

    private var isLate: Bool {
        if case .lateNotice = alert { true } else { false }
    }

    private var time: String {
        let text = PrayerConfiguration.current?.timeText
            ?? PrayerTimeText(language: CityCatalog.language, region: .current, timeZone: .current)
        return text.shortTime(alert.event.time)
    }
}

private struct AdhanDismissButton: View {
    let alert: PrayerAlert

    var body: some View {
        Button {
            AdhanController.shared.dismiss(alert)
        } label: {
            Group {
                switch alert {
                case .adhan: Text("Stop")
                case .silent, .lateNotice: Text("OK")
                }
            }
            .font(.system(size: 11))
            .foregroundStyle(.white)
            .padding(.horizontal, 10)
            .padding(.vertical, 3)
            .background(Color.prayerControl, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .fixedSize()
    }
}

private struct AdhanLevelMeter: View {
    private let weights = [0.45, 0.85, 0.6, 1, 0.4]

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.12)) { _ in
            let level = AdhanController.shared.meterLevel()
            HStack(spacing: 2) {
                ForEach(weights.indices, id: \.self) { index in
                    Capsule()
                        .fill(Color.prayerGold)
                        .frame(width: 2, height: 3 + 12 * weights[index] * level)
                }
            }
            .frame(height: 15)
            .animation(.linear(duration: 0.12), value: level)
        }
        .accessibilityHidden(true)
    }
}

private extension View {
    func expiresWithoutSound(_ alert: PrayerAlert) -> some View {
        task(id: alert) {
            if case .adhan = alert { return }
            AdhanController.shared.alertShown(alert)
            do {
                try await Task.sleep(for: AdhanController.noticeDuration, clock: .suspending)
                AdhanController.shared.dismiss(alert)
            } catch {}
        }
    }
}

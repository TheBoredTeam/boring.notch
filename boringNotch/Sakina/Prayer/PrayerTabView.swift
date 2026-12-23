import SakinaKit
import SwiftUI

struct PrayerTabView: View {
    @State private var model: PrayerViewModel

    init(model: PrayerViewModel? = nil) {
        _model = State(initialValue: model ?? PrayerViewModel())
    }

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .task {
                await model.run()
            }
    }

    @ViewBuilder
    private var content: some View {
        switch model.state {
        case .needsCity:
            message("Choose your city")
        case .unavailable:
            message("Prayer times aren't available for this location.")
        case .ready(let day):
            VStack(spacing: 8) {
                header(day)
                nextPrayer(day)
                times(day)
            }
        }
    }

    private func message(_ title: LocalizedStringKey) -> some View {
        VStack(spacing: 10) {
            Image(systemName: "moon.stars.fill")
                .font(.title2)
                .foregroundStyle(Color.prayerGold)
            Text(title)
                .font(.headline)
                .foregroundStyle(.white)
            Button("Open Prayer Settings") {
                SettingsNavigation.shared.showPrayerSettings()
            }
        }
    }

    private func header(_ day: PrayerViewModel.Day) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(day.hijriDate)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white)
            Spacer()
            Text("\(day.city) · \(day.method)")
                .font(.system(size: 11))
                .foregroundStyle(Color.prayerSecondary)
        }
        .lineLimit(1)
    }

    private func nextPrayer(_ day: PrayerViewModel.Day) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 1) {
                Text("Next prayer")
                    .font(.system(size: 10))
                    .foregroundStyle(Color.prayerSecondary)
                Text("\(day.next.prayer.title) · \(day.nextTime)")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(.white)
            }
            Spacer()
            Text(model.countdown)
                .font(.system(size: 20, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(Color.prayerGold)
                .environment(\.layoutDirection, .leftToRight)
        }
        .lineLimit(1)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(Color.prayerCard, in: RoundedRectangle(cornerRadius: 12))
        .accessibilityElement(children: .combine)
    }

    private func times(_ day: PrayerViewModel.Day) -> some View {
        HStack(spacing: 4) {
            ForEach(day.rows) { row in
                VStack(spacing: 1) {
                    Text(row.prayer.title)
                        .font(.system(size: 10.5))
                        .foregroundStyle(row.isCurrent ? Color.prayerGreen : Color.prayerSecondary)
                    Text(row.time)
                        .font(.system(size: 13))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                }
                .lineLimit(1)
                .opacity(row.prayer == .sunrise ? 0.5 : 1)
                .padding(.vertical, 5)
                .frame(maxWidth: .infinity)
                .background(
                    row.isCurrent ? Color.prayerCurrent : .clear,
                    in: RoundedRectangle(cornerRadius: 9)
                )
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(row.isCurrent ? .isSelected : [])
            }
        }
    }
}

extension Color {
    static let prayerGold = Color(red: 232 / 255, green: 195 / 255, blue: 106 / 255)
    static let prayerGreen = Color(red: 52 / 255, green: 199 / 255, blue: 89 / 255)
    static let prayerCurrent = Color(red: 22 / 255, green: 48 / 255, blue: 30 / 255)
    static let prayerCard = Color(red: 28 / 255, green: 28 / 255, blue: 30 / 255)
    static let prayerControl = Color(red: 44 / 255, green: 44 / 255, blue: 46 / 255)
    static let prayerSecondary = Color(red: 142 / 255, green: 142 / 255, blue: 147 / 255)
}

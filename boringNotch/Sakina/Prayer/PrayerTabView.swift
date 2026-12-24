import SakinaKit
import SwiftUI

struct PrayerTabView: View {
    private let services: WorshipServices
    @State private var model: PrayerViewModel

    init(services: WorshipServices) {
        self.services = services
        _model = State(initialValue: PrayerViewModel(services: services))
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
        PageMessage(
            icon: "moon.stars.fill", title: title, button: "Open Prayer Settings",
            action: SettingsNavigation.shared.showPrayerSettings
        )
    }

    private func header(_ day: PrayerViewModel.Day) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(day.hijriDate)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white)
            Spacer()
            if services.store.isSaving(on: day.worshipDay) {
                Text("\(day.city) · \(day.method)")
                    .font(.system(size: 11))
                    .foregroundStyle(Color.prayerSecondary)
            } else {
                NotSavingText()
            }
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
        let marked = services.store.summary(of: day.worshipDay).prayers
        return HStack(spacing: 4) {
            ForEach(day.rows) { row in
                let isMarked = marked.contains(row.prayer)
                if row.isOpen {
                    Button {
                        services.toggle(row.prayer, on: day.worshipDay)
                    } label: {
                        cell(row, isMarked: isMarked)
                    }
                    .buttonStyle(.plain)
                    .accessibilityValue(isMarked ? "Marked" : "Not marked")
                    .accessibilityAddTraits(row.isCurrent ? .isSelected : [])
                } else {
                    let closedCell = cell(row, isMarked: isMarked ? true : nil)
                        .accessibilityElement(children: .combine)
                        .accessibilityAddTraits(row.isCurrent ? .isSelected : [])
                    if isMarked {
                        closedCell.accessibilityValue("Marked")
                    } else {
                        closedCell
                    }
                }
            }
        }
    }

    private func cell(_ row: PrayerViewModel.Row, isMarked: Bool?) -> some View {
        VStack(spacing: 1) {
            HStack(spacing: 4) {
                if let isMarked {
                    MarkCircle(isMarked: isMarked)
                }
                Text(row.prayer.title)
                    .font(.system(size: 10.5))
                    .foregroundStyle(row.isCurrent ? Color.prayerGreen : Color.prayerSecondary)
            }
            .frame(height: MarkCircle.size)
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
        .contentShape(Rectangle())
    }
}

struct MarkCircle: View {
    static let size: CGFloat = 14

    let isMarked: Bool

    var body: some View {
        ZStack {
            if isMarked {
                Circle()
                    .fill(Color.prayerGreen)
                Image(systemName: "checkmark")
                    .font(.system(size: 7.5, weight: .bold))
                    .foregroundStyle(.black)
            } else {
                Circle()
                    .strokeBorder(Color.prayerSecondary.opacity(0.75), lineWidth: 1.4)
            }
        }
        .frame(width: Self.size, height: Self.size)
        .accessibilityHidden(true)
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

import Defaults
import SakinaKit
import SwiftUI

struct MyDayView: View {
    private static let fardPrayers = SakinaPrayer.allCases.filter { $0 != .sunrise }

    @Default(.showsSunnah) private var showsSunnah
    @Default(.quranDailyPages) private var dailyPages
    @Default(.quranCurrentPage) private var currentPage

    let services: WorshipServices
    let onScrollAreaHover: (Bool) -> Void

    var body: some View {
        let day = services.today
        let summary = services.store.summary(of: day)
        let sunnah = showsSunnah ? SunnahPrayer.allCases : []
        let extras = services.store.extras(on: day)
        VStack(spacing: 8) {
            header(summary, isSaving: services.store.isSaving(on: day))
            if !sunnah.isEmpty || !extras.isEmpty {
                ChipArea(onScrollAreaHover: onScrollAreaHover) {
                    ForEach(sunnah, id: \.self) { prayer in
                        WorshipChip(title: title(of: prayer), isMarked: summary.sunnah.contains(prayer)) {
                            services.toggle(prayer)
                        }
                    }
                    ForEach(extras) { extra in
                        WorshipChip(title: extra.name, isMarked: summary.extras.contains(extra.id)) {
                            services.toggle(extra: extra.id)
                        }
                        .help(extra.name)
                    }
                }
            }
            QuranRow(
                progress: QuranProgress(pagesToday: summary.quranPages, currentPage: currentPage),
                target: max(dailyPages, 1),
                text: services.timeText,
                add: services.addQuranPage,
                undo: services.undoQuranPage
            )
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func header(_ summary: DaySummary, isSaving: Bool) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(showsSunnah ? "Sunnah and extra worship" : "My day")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white)
            Spacer()
            if isSaving {
                let marked = Self.fardPrayers.filter(summary.prayers.contains).count
                let text = services.timeText
                Text("Fard prayers \(text.number(marked)) of \(text.number(Self.fardPrayers.count))")
                    .font(.system(size: 11))
                    .foregroundStyle(Color.prayerSecondary)
            } else {
                NotSavingText()
            }
        }
        .lineLimit(1)
    }

    private func title(of prayer: SunnahPrayer) -> String {
        guard let rakaat = prayer.rakaat else { return prayer.title }
        return String(
            localized: "Sunnah with rakaat",
            defaultValue: "\(prayer.title) · \(services.timeText.number(rakaat))"
        )
    }
}

private struct ChipArea<Chips: View>: View {
    private static var spacing: CGFloat { 5 }
    private static var maxHeight: CGFloat { WorshipChip.height * 2 + spacing }

    let onScrollAreaHover: (Bool) -> Void
    @ViewBuilder let chips: Chips

    @State private var isScrollable = false

    var body: some View {
        ScrollArea(onOverflowChange: { isScrollable = $0 }) {
            FlowLayout(spacing: Self.spacing) {
                chips
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxHeight: Self.maxHeight)
        .fixedSize(horizontal: false, vertical: true)
        .onScrollAreaHover(whileScrollable: isScrollable, onScrollAreaHover)
    }
}

private struct WorshipChip: View {
    static let height: CGFloat = 22

    let title: String
    let isMarked: Bool
    let toggle: () -> Void

    var body: some View {
        Button(action: toggle) {
            HStack(spacing: 4) {
                MarkCircle(isMarked: isMarked)
                Text(title)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.white)
                    .lineLimit(1)
            }
            .padding(.leading, 6)
            .padding(.trailing, 10)
            .frame(height: Self.height)
            .background(isMarked ? Color.prayerCurrent : Color.prayerCard, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityValue(isMarked ? "Marked" : "Not marked")
    }
}

private struct QuranRow: View {
    let progress: QuranProgress
    let target: Int
    let text: PrayerTimeText
    let add: () -> Void
    let undo: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            HStack(spacing: 10) {
                Text("Quran")
                    .fontWeight(.bold)
                track
                Text(count)
                    .monospacedDigit()
                Text(place)
                    .monospacedDigit()
                    .foregroundStyle(Color.prayerSecondary)
            }
            .font(.system(size: 12))
            .foregroundStyle(.white)
            .lineLimit(1)
            .accessibilityElement(children: .combine)
            button("minus", label: "Remove a page", action: undo)
                .disabled(progress.pagesToday == 0)
            button("plus", label: "Add a page", action: add)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 5)
        .background(Color.prayerCard, in: RoundedRectangle(cornerRadius: 12))
    }

    private var track: some View {
        GeometryReader { proxy in
            Rectangle()
                .fill(Color.prayerGold)
                .frame(width: proxy.size.width * min(Double(progress.pagesToday) / Double(target), 1))
        }
        .background(Color.prayerSecondary.opacity(0.26))
        .clipShape(Capsule())
        .frame(height: 5)
        .accessibilityHidden(true)
    }

    private var count: String {
        String(localized: "\(text.number(progress.pagesToday)) of \(target) pages", locale: text.locale)
    }

    private var place: String {
        let surah = QuranPages.surah(onPage: progress.currentPage).name.text(in: CityCatalog.language)
        return String(localized: "p. \(text.number(progress.currentPage)) · \(surah)")
    }

    private func button(_ symbol: String, label: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 20, height: 20)
                .background(Color.prayerControl, in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityValue(count)
    }
}

private extension SunnahPrayer {
    var title: String {
        switch self {
        case .beforeFajr: String(localized: "Fajr sunnah")
        case .beforeDhuhr: String(localized: "Before Dhuhr")
        case .afterDhuhr: String(localized: "After Dhuhr")
        case .afterMaghrib: String(localized: "After Maghrib")
        case .afterIsha: String(localized: "After Isha")
        case .duha: String(localized: "Duha")
        case .witr: String(localized: "Witr")
        }
    }
}

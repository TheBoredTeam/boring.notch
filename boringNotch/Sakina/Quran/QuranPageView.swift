import SakinaKit
import SwiftUI

struct QuranPageView: View {
    private enum Section {
        case radio, surahs
    }

    let text: PrayerTimeText
    let openings: Int
    let onScrollAreaHover: (Bool) -> Void

    @State private var chosenSection: Section?
    private let player = QuranPlayer.shared

    var body: some View {
        Group {
            if chosenSection == nil, case .surah(let reciter, let number) = player.item {
                RecitationView(
                    player: player, reciter: reciter, surah: number, text: text, onScrollAreaHover: onScrollAreaHover,
                    close: { chosenSection = .surahs }
                )
            } else {
                VStack(spacing: 8) {
                    HStack(spacing: 10) {
                        sections
                        Spacer()
                        current
                    }
                    .frame(height: 24)
                    choice
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onChange(of: player.item) { old, new in
            if case .surah = old, new == nil, chosenSection == nil { chosenSection = .surahs }
        }
        .onChange(of: openings) { chosenSection = nil }
    }

    private var section: Section { chosenSection ?? .radio }

    @ViewBuilder
    private var choice: some View {
        switch section {
        case .radio: StationGrid(player: player, onScrollAreaHover: onScrollAreaHover)
        case .surahs: SurahPicker(text: text, onScrollAreaHover: onScrollAreaHover, play: play)
        }
    }

    private var sections: some View {
        HStack(spacing: 0) {
            sectionButton("Radio", .radio)
            sectionButton("Surahs", .surahs)
        }
        .padding(2)
        .background(Color.prayerCard, in: Capsule())
    }

    private func sectionButton(_ title: LocalizedStringKey, _ target: Section) -> some View {
        Button {
            chosenSection = target
        } label: {
            Text(title)
                .font(.system(size: 11.5))
                .foregroundStyle(section == target ? Color.prayerGold : Color.prayerSecondary)
                .padding(.horizontal, 13)
                .frame(height: 20)
                .background(section == target ? Color.prayerGold.opacity(0.25) : .clear, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(section == target ? .isSelected : [])
    }

    @ViewBuilder
    private var current: some View {
        switch player.item {
        case .station(let id):
            if player.phase == .playing, let station = QuranStations.all.first(where: { $0.id == id }) {
                HStack(spacing: 7) {
                    HStack(spacing: 4) {
                        Circle()
                            .frame(width: 6, height: 6)
                        Text("LIVE")
                            .font(.system(size: 10.5, weight: .semibold))
                    }
                    .foregroundStyle(.red)
                    Text(station.name.text(in: CityCatalog.language))
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(.white)
                }
                .lineLimit(1)
                .accessibilityElement(children: .combine)
            }
        case .surah(_, let number):
            let name = QuranPages.surahNames[number - 1].text(in: CityCatalog.language)
            Button {
                chosenSection = nil
            } label: {
                HStack(spacing: 4) {
                    Text(name)
                        .font(.system(size: 11.5, weight: .semibold))
                    Image(systemName: "chevron.forward")
                        .font(.system(size: 9, weight: .bold))
                }
                .foregroundStyle(Color.prayerGold)
                .lineLimit(1)
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Back to the verse")
            .accessibilityValue(name)
        case nil:
            EmptyView()
        }
    }

    private func play(_ item: QuranItem) {
        if player.item != item || player.phase != .playing && player.phase != .connecting {
            player.choose(item)
        }
        chosenSection = nil
    }
}

import Defaults
import SakinaKit
import SwiftUI

struct SurahPicker: View {
    private enum Menu {
        case reciter, surah
    }

    private static let playWidth: CGFloat = 56
    private static let spacing: CGFloat = 8

    @Default(.defaultReciter) private var savedReciter
    @Default(.lastSurah) private var savedSurah

    let text: PrayerTimeText
    let onScrollAreaHover: (Bool) -> Void
    let play: (QuranItem) -> Void

    @State private var openMenu: Menu?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: Self.spacing) {
                box("Reciter", value: name(of: reciter.id), menu: .reciter)
                box("Surah", value: title(of: surah), menu: .surah)
                Button {
                    play(.surah(reciter: reciter.id, number: surah))
                } label: {
                    Image(systemName: "play.fill")
                        .font(.system(size: 17))
                        .foregroundStyle(.black)
                        .frame(width: Self.playWidth)
                        .frame(maxHeight: .infinity)
                        .background(Color.prayerGold, in: RoundedRectangle(cornerRadius: 12))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Play")
            }
            .fixedSize(horizontal: false, vertical: true)
            Text("Recitations from [mp3quran.net](https://www.mp3quran.net) · verse timing is automatic and can be wrong")
                .font(.system(size: 10.5))
                .foregroundStyle(Color.prayerSecondary)
                .tint(Color.prayerGold)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay { menu }
    }

    @ViewBuilder
    private var menu: some View {
        switch openMenu {
        case .reciter:
            NotchMenu(
                options: Recitations.reciters.map(\.id), selection: reciter.id, title: name(of:),
                onScrollAreaHover: onScrollAreaHover,
                choose: {
                    savedReciter = $0
                    openMenu = nil
                },
                close: { openMenu = nil }
            )
        case .surah:
            NotchMenu(
                options: Array(1...QuranPages.surahNames.count), selection: surah, title: title(of:),
                alignment: .topTrailing,
                insets: EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: Self.playWidth + Self.spacing),
                onScrollAreaHover: onScrollAreaHover,
                choose: {
                    savedSurah = $0
                    openMenu = nil
                },
                close: { openMenu = nil }
            )
        case nil:
            EmptyView()
        }
    }

    private var reciter: Reciter {
        Recitations.reciters.first { $0.id == savedReciter } ?? Recitations.reciters[0]
    }

    private var surah: Int {
        min(max(savedSurah, 1), QuranPages.surahNames.count)
    }

    private func name(of id: Reciter.ID) -> String {
        Recitations.reciters.first { $0.id == id }?.name.text(in: CityCatalog.language) ?? ""
    }

    private func title(of surah: Int) -> String {
        let name = QuranPages.surahNames[surah - 1].text(in: CityCatalog.language)
        return String(localized: "Surah with number", defaultValue: "\(text.number(surah)) · \(name)")
    }

    private func box(_ label: LocalizedStringKey, value: String, menu: Menu) -> some View {
        Button {
            openMenu = menu
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 1) {
                    Text(label)
                        .font(.system(size: 10.5))
                        .foregroundStyle(Color.prayerSecondary)
                    Text(value)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white)
                        .minimumScaleFactor(0.8)
                }
                .lineLimit(1)
                Spacer(minLength: 0)
                Image(systemName: "chevron.down")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.white)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Color.prayerCard, in: RoundedRectangle(cornerRadius: 12))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityValue(value)
    }
}

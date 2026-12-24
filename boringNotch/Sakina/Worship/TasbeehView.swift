import Defaults
import SakinaKit
import SwiftUI

struct TasbeehView: View {
    @Default(.tasbeehPhrase) private var savedPhrase
    @Default(.tasbeehTarget) private var savedTarget
    @State private var isChoosingTarget = false

    let services: WorshipServices
    let openings: Int

    var body: some View {
        let choice = TasbeehChoice(savedPhrase: savedPhrase, target: savedTarget)
        let tasbeeh = services.store.tasbeeh(on: services.today, target: choice.target)
        VStack(spacing: 2) {
            HStack {
                targetButton(choice.target)
                Spacer()
                if !services.store.isSaving(on: services.today) {
                    NotSavingText()
                    Spacer()
                }
                resetButton(tasbeeh)
            }
            .frame(height: 20)
            HStack(spacing: 14) {
                VStack(spacing: 6) {
                    phraseArea(choice.phrase, tasbeeh: tasbeeh)
                    chips(selection: choice.phrase)
                    Text("\(services.timeText.number(tasbeeh.total)) today")
                        .font(.system(size: 10.5))
                        .monospacedDigit()
                        .foregroundStyle(Color.prayerSecondary)
                        .lineLimit(1)
                }
                ring(tasbeeh)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .overlay {
            if isChoosingTarget {
                NotchMenu(
                    options: TasbeehTarget.allCases,
                    selection: choice.target,
                    title: title(of:),
                    choose: { target in
                        services.chooseTasbeeh { $0.target = target }
                        isChoosingTarget = false
                    },
                    close: { isChoosingTarget = false }
                )
                .padding(.top, 24)
            }
        }
        .onChange(of: openings) {
            isChoosingTarget = false
        }
    }

    private func targetButton(_ target: TasbeehTarget) -> some View {
        Button {
            isChoosingTarget.toggle()
        } label: {
            HStack(spacing: 4) {
                Text("Target: \(title(of: target))")
                    .font(.system(size: 13, weight: .semibold))
                Image(systemName: "chevron.down")
                    .font(.system(size: 9, weight: .semibold))
            }
            .foregroundStyle(.white)
            .lineLimit(1)
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Target")
        .accessibilityValue(title(of: target))
    }

    private func resetButton(_ tasbeeh: Tasbeeh) -> some View {
        Button(action: services.resetTasbeeh) {
            Image(systemName: "arrow.counterclockwise")
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 20, height: 20)
                .background(Color.prayerControl, in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(tasbeeh.count == 0)
        .accessibilityLabel("Reset count")
    }

    private func phraseArea(_ phrase: String, tasbeeh: Tasbeeh) -> some View {
        Button(action: services.countTasbeeh) {
            Text(phrase)
                .font(.dhikr(size: 26))
                .foregroundStyle(.white)
                .lineLimit(1)
                .environment(\.layoutDirection, .rightToLeft)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Count \(phrase)")
        .accessibilityValue(spokenCount(tasbeeh))
    }

    private func chips(selection: String) -> some View {
        HStack(spacing: 5) {
            ForEach(AdhkarLibrary.tasbeehPhrases, id: \.self) { phrase in
                let isSelected = phrase == selection
                Button {
                    services.chooseTasbeeh { $0.phrase = phrase }
                } label: {
                    Text(phrase)
                        .font(.dhikr(size: 11.5))
                        .foregroundStyle(isSelected ? Color.prayerGold : .white)
                        .lineLimit(1)
                        .padding(.horizontal, 10)
                        .frame(height: 22)
                        .background(isSelected ? Color.prayerGold.opacity(0.25) : Color.prayerCard, in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
    }

    private func ring(_ tasbeeh: Tasbeeh) -> some View {
        let target = tasbeeh.target.rawValue
        return Button(action: services.countTasbeeh) {
            CountRing(
                fraction: target > 0 ? Double(tasbeeh.count) / Double(target) : 0,
                value: services.timeText.number(tasbeeh.count),
                caption: target > 0 ? String(localized: "of \(services.timeText.number(target))") : nil
            )
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Count")
        .accessibilityValue(spokenCount(tasbeeh))
    }

    private func spokenCount(_ tasbeeh: Tasbeeh) -> String {
        let target = tasbeeh.target.rawValue
        return target > 0
            ? services.timeText.progress(tasbeeh.count, of: target)
            : services.timeText.number(tasbeeh.count)
    }

    private func title(of target: TasbeehTarget) -> String {
        target.rawValue > 0 ? services.timeText.number(target.rawValue) : String(localized: "None")
    }
}

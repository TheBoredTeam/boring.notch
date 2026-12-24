import SakinaKit
import SwiftUI

struct AdhkarView: View {
    @State private var model: AdhkarViewModel
    @State private var isChoosingSet = false
    @State private var scrollableStep: DhikrStep.ID?

    private let services: WorshipServices
    private let worshipState: WorshipNotchState
    private let onScrollAreaHover: (Bool) -> Void

    init(services: WorshipServices, worshipState: WorshipNotchState, onScrollAreaHover: @escaping (Bool) -> Void) {
        self.services = services
        self.worshipState = worshipState
        self.onScrollAreaHover = onScrollAreaHover
        _model = State(initialValue: AdhkarViewModel(services: services, worshipState: worshipState))
    }

    var body: some View {
        let session = model.session
        let isFinished = model.isFinished
        let step = isFinished ? nil : session.current
        VStack(spacing: 2) {
            HStack(spacing: 6) {
                setButton
                Spacer()
                if !services.store.isSaving(on: services.today) {
                    NotSavingText()
                    Spacer()
                }
                if step != nil {
                    navigation(session)
                }
            }
            .frame(height: 20)
            Group {
                if let step {
                    dhikr(step, count: session.counts[step.id, default: 0])
                } else if isFinished {
                    PageMessage(
                        icon: "checkmark.circle.fill",
                        title: model.startsAgainAtNextPrayer ? "Done for this prayer" : "Done for today",
                        button: "Start again",
                        action: model.startAgain
                    )
                } else {
                    PageMessage(
                        icon: "book.fill", title: "Add your adhkar in Settings", button: "Open Settings",
                        action: SettingsNavigation.shared.showWorshipSettings
                    )
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .overlay {
            if isChoosingSet {
                NotchMenu(
                    options: AdhkarSetID.allCases,
                    selection: model.set,
                    title: \.title,
                    choose: {
                        model.choose($0)
                        isChoosingSet = false
                    },
                    close: { isChoosingSet = false }
                )
                .padding(.top, 24)
            }
        }
        .onScrollAreaHover(whileScrollable: step != nil && step?.id == scrollableStep, onScrollAreaHover)
        .onChange(of: worshipState.openings) {
            isChoosingSet = false
            model.open()
        }
    }

    private var setButton: some View {
        Button {
            isChoosingSet.toggle()
        } label: {
            HStack(spacing: 4) {
                Text(model.set.title)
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
        .accessibilityLabel("Adhkar set")
        .accessibilityValue(model.set.title)
    }

    @ViewBuilder
    private func navigation(_ session: AdhkarSession) -> some View {
        Text(services.timeText.progress(session.index + 1, of: session.stepCount))
            .font(.system(size: 11))
            .monospacedDigit()
            .foregroundStyle(Color.prayerSecondary)
        navigationButton("chevron.backward", label: "Previous dhikr", action: model.back)
            .disabled(session.isFirst)
        navigationButton("chevron.forward", label: "Next dhikr", action: model.forward)
            .disabled(session.isLast && !session.isComplete)
    }

    private func navigationButton(
        _ symbol: String, label: LocalizedStringKey, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 20, height: 20)
                .background(Color.prayerControl, in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private func dhikr(_ step: DhikrStep, count: Int) -> some View {
        HStack(spacing: 14) {
            Color.clear
                .accessibilityElement()
                .accessibilityLabel(step.text)
                .accessibilityValue(services.timeText.progress(count, of: step.count))
                .accessibilityAddTraits(.isButton)
                .accessibilityAction(.default, model.count)
                .overlay {
                    DhikrText(step: step, source: source(of: step), count: model.count) { scrolls in
                        if scrolls {
                            scrollableStep = step.id
                        } else if scrollableStep == step.id {
                            scrollableStep = nil
                        }
                    }
                    .equatable()
                }
                .contentShape(Rectangle())
                .onTapGesture(perform: model.count)
            Button(action: model.count) {
                CountRing(
                    fraction: Double(count) / Double(max(step.count, 1)),
                    value: services.timeText.number(count),
                    caption: String(localized: "of \(services.timeText.number(step.count))")
                )
                .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Count")
            .accessibilityValue(services.timeText.progress(count, of: step.count))
        }
    }

    private func source(of step: DhikrStep) -> String? {
        step.source.map { services.timeText.digits(in: $0.text(in: CityCatalog.language)) }
    }
}

private struct DhikrText: View, Equatable {
    let step: DhikrStep
    let source: String?
    let count: () -> Void
    let onOverflowChange: (Bool) -> Void

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.step == rhs.step && lhs.source == rhs.source
    }

    var body: some View {
        ViewThatFits(in: .vertical) {
            ForEach([8, 4, 0], id: \.self) { lineSpacing in
                whole(size: size, lineSpacing: lineSpacing)
            }
            whole(size: size - 1, lineSpacing: 0)
            aboveSource {
                ScrollArea(scrollsByDragging: true, onOverflowChange: onOverflowChange) {
                    text(size: size, lineSpacing: 3)
                }
                .id(step.id)
            }
        }
    }

    private var size: CGFloat {
        step.isLong ? 15 : 19
    }

    private func whole(size: CGFloat, lineSpacing: CGFloat) -> some View {
        aboveSource {
            text(size: size, lineSpacing: lineSpacing)
            Spacer(minLength: 0)
                .frame(maxHeight: 3)
        }
    }

    private func aboveSource(@ViewBuilder _ text: () -> some View) -> some View {
        VStack(spacing: 0) {
            text()
                .accessibilityHidden(true)
            if let source {
                Text(source)
                    .font(.system(size: 10.5))
                    .foregroundStyle(Color.prayerSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 1)
            }
        }
    }

    private func text(size: CGFloat, lineSpacing: CGFloat) -> some View {
        Button(action: count) {
            Text(step.text)
                .font(.dhikr(size: size))
                .lineSpacing(lineSpacing)
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .environment(\.layoutDirection, .rightToLeft)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.vertical, lineSpacing / 2)
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

private extension AdhkarSetID {
    var title: String {
        switch self {
        case .morning: String(localized: "Morning adhkar")
        case .evening: String(localized: "Evening adhkar")
        case .afterPrayer: String(localized: "After-prayer adhkar")
        case .mine: String(localized: "My adhkar")
        }
    }
}

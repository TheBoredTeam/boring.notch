import Defaults
import SwiftUI

struct WorshipTabView: View {
    @Default(.worshipPage) private var page
    @Environment(WorshipNotchState.self) private var worshipState
    private let services: WorshipServices
    private let onScrollAreaHover: (Bool) -> Void

    init(services: WorshipServices? = nil, onScrollAreaHover: @escaping (Bool) -> Void) {
        self.services = services ?? .shared
        self.onScrollAreaHover = onScrollAreaHover
    }

    var body: some View {
        HStack(spacing: 12) {
            WorshipRail(selection: $page)
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(InactiveAppTooltips())
    }

    @ViewBuilder
    private var content: some View {
        switch page {
        case .times:
            PrayerTabView(services: services)
        case .day:
            MyDayView(services: services, onScrollAreaHover: onScrollAreaHover)
        case .adhkar:
            AdhkarView(services: services, worshipState: worshipState, onScrollAreaHover: onScrollAreaHover)
        case .tasbeeh:
            TasbeehView(services: services, openings: worshipState.openings)
        case .quran:
            QuranPageView(
                text: services.timeText, openings: worshipState.openings, onScrollAreaHover: onScrollAreaHover
            )
        }
    }
}

private struct WorshipRail: View {
    @Binding var selection: WorshipPage

    var body: some View {
        VStack(spacing: 2) {
            ForEach(WorshipPage.allCases, id: \.self) { page in
                Button {
                    selection = page
                } label: {
                    Image(systemName: page.icon)
                        .font(.system(size: 14))
                        .foregroundStyle(page == selection ? Color.prayerGold : Color.prayerSecondary)
                        .frame(width: 32, height: 26)
                        .background(
                            page == selection ? Color.prayerControl : .clear,
                            in: RoundedRectangle(cornerRadius: 8)
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(page.title)
                .accessibilityLabel(page.title)
                .accessibilityAddTraits(page == selection ? .isSelected : [])
            }
        }
        .accessibilityElement(children: .contain)
    }
}

private struct InactiveAppTooltips: NSViewRepresentable {
    final class WindowConfigurator: NSView {
        override func viewWillMove(toWindow newWindow: NSWindow?) {
            super.viewWillMove(toWindow: newWindow)
            newWindow?.allowsToolTipsWhenApplicationIsInactive = true
        }
    }

    func makeNSView(context: Context) -> WindowConfigurator {
        WindowConfigurator()
    }

    func updateNSView(_ nsView: WindowConfigurator, context: Context) {}
}

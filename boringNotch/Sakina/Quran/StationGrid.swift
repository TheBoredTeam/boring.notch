import SakinaKit
import SwiftUI

struct StationGrid: View {
    let player: QuranPlayer
    let onScrollAreaHover: (Bool) -> Void

    @Environment(\.openURL) private var openURL
    @State private var isScrollable = false

    var body: some View {
        ScrollArea(onOverflowChange: { isScrollable = $0 }) {
            LazyVGrid(columns: Array(repeating: GridItem(spacing: 6), count: 3), spacing: 6) {
                ForEach(QuranStations.all) { station in
                    switch station.source {
                    case .stream:
                        StationTile(station: station, state: state(of: station)) {
                            player.choose(.station(station.id))
                        }
                    case .page(let page):
                        StationTile(station: station, state: .page) {
                            openURL(page)
                        }
                    }
                }
            }
        }
        .onScrollAreaHover(whileScrollable: isScrollable, onScrollAreaHover)
    }

    private func state(of station: QuranStation) -> StationTile.State {
        guard player.item == .station(station.id) else { return .off }
        return switch player.phase {
        case .connecting: .connecting
        case .playing: .playing
        case .failed: .failed
        case .idle, .stopped: .off
        }
    }
}

private struct StationTile: View {
    enum State {
        case off, connecting, playing, failed, page
    }

    let station: QuranStation
    let state: State
    let action: () -> Void

    var body: some View {
        let name = station.name.text(in: CityCatalog.language)
        Button(action: action) {
            HStack(spacing: 8) {
                icon
                    .frame(width: 15, height: 15)
                VStack(alignment: .leading, spacing: 1) {
                    Text(name)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white)
                        .minimumScaleFactor(0.65)
                    Text(detail)
                        .font(.system(size: 10.5))
                        .foregroundStyle(isOn ? Color.prayerGold : Color.prayerSecondary)
                        .minimumScaleFactor(0.8)
                }
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 10)
            .frame(height: 42)
            .background(
                isOn ? Color.prayerGold.opacity(0.25) : Color.prayerCard, in: RoundedRectangle(cornerRadius: 11)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(name)
        .accessibilityLabel(Text("\(name), \(detail)"))
        .accessibilityValue(spokenState)
        .accessibilityAddTraits(state == .page ? .isLink : [])
    }

    private var isOn: Bool {
        state == .playing || state == .connecting
    }

    private var detail: String {
        switch state {
        case .page: String(localized: "Opens the official site")
        case .failed: String(localized: "Not answering, try again")
        case .off, .connecting, .playing: station.detail.text(in: CityCatalog.language)
        }
    }

    private var spokenState: String {
        switch state {
        case .off: String(localized: "Not playing")
        case .connecting: String(localized: "Connecting")
        case .playing: String(localized: "Playing")
        case .failed, .page: ""
        }
    }

    @ViewBuilder
    private var icon: some View {
        switch state {
        case .off: symbol("play.fill")
        case .connecting: ProgressView().controlSize(.small)
        case .playing: symbol("stop.fill")
        case .failed: symbol("arrow.clockwise")
        case .page: symbol("arrow.up.right")
        }
    }

    private func symbol(_ name: String) -> some View {
        Image(systemName: name)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(isOn ? Color.prayerGold : Color.prayerSecondary)
    }
}

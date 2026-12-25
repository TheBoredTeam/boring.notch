import SwiftUI

struct LineFollower<Lines: Equatable, Content: View>: View {
    private struct Wait: Equatable {
        let lines: Lines
        let isPlaying: Bool
        let rate: Double
        let jump: Int
        let wakeUps: Int
    }

    let lines: Lines
    let place: (Date) -> TimeInterval
    let isPlaying: Bool
    let rate: Double
    let jump: Int
    let nextChange: (TimeInterval) -> TimeInterval?
    @ViewBuilder let content: (TimeInterval) -> Content

    @State private var wakeUps = 0

    var body: some View {
        content(place(.now))
            .task(id: Wait(lines: lines, isPlaying: isPlaying, rate: rate, jump: jump, wakeUps: wakeUps)) {
                let now = place(.now)
                guard isPlaying, let next = nextChange(now) else { return }
                try? await Task.sleep(for: .seconds(max((next - now) / rate, 0.05)), tolerance: .milliseconds(50))
                if !Task.isCancelled { wakeUps += 1 }
            }
    }
}

import SwiftUI

struct PlaceFollower<Content: View>: View {
    let player: QuranPlayer?
    let jump: Int
    @ViewBuilder let content: () -> Content

    var body: some View {
        if let player, let timeline = player.timeline {
            LineFollower(
                lines: timeline, place: { _ in player.playedPlace }, isPlaying: player.isAdvancing, rate: 1,
                jump: jump, nextChange: timeline.nextChange
            ) { _ in
                content()
            }
        } else {
            content()
        }
    }
}

import SwiftUI

struct LiveMark: View {
    @ObservedObject private var music = MusicManager.shared

    var body: some View {
        HStack(spacing: 4) {
            if music.quranPlayer?.phase == .failed {
                Text("Not answering, try again")
            } else if music.isConnecting {
                Text("Connecting")
            } else {
                Circle()
                    .frame(width: 6, height: 6)
                Text("LIVE")
                    .fontWeight(.semibold)
            }
        }
        .font(.system(size: 10.5))
        .foregroundStyle(music.isPlaying ? Color.red : Color.prayerSecondary)
        .lineLimit(1)
        .accessibilityElement(children: .combine)
    }
}

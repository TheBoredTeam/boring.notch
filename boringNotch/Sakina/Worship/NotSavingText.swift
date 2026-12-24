import SwiftUI

struct NotSavingText: View {
    var body: some View {
        Text("Marks aren't being saved right now.")
            .font(.system(size: 11))
            .foregroundStyle(Color.prayerSecondary)
            .lineLimit(1)
    }
}

import SwiftUI

struct PageMessage: View {
    let icon: String
    let title: LocalizedStringKey
    let button: LocalizedStringKey
    let action: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundStyle(Color.prayerGold)
            Text(title)
                .font(.headline)
                .foregroundStyle(.white)
            Button(button, action: action)
        }
    }
}

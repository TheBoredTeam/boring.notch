import SwiftUI

struct DhikrReminderView: View {
    let phrase: String

    var body: some View {
        BalancedLines(maxWidth: 240) {
            Text(phrase)
                .font(.dhikr(size: 15))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
        }
        .environment(\.layoutDirection, .rightToLeft)
        .padding(.top, 4)
        .padding(.bottom, 10)
    }
}

private struct BalancedLines: Layout {
    let maxWidth: CGFloat

    func makeCache(subviews: Subviews) -> ProposedViewSize {
        let widest = ProposedViewSize(width: maxWidth, height: nil)
        guard let text = subviews.first else { return widest }
        let height = text.sizeThatFits(widest).height
        return stride(from: maxWidth, to: 0, by: -4)
            .map { ProposedViewSize(width: $0, height: nil) }
            .prefix { text.sizeThatFits($0).height <= height }
            .last ?? widest
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ProposedViewSize) -> CGSize {
        subviews.first?.sizeThatFits(cache) ?? .zero
    }

    func placeSubviews(
        in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ProposedViewSize
    ) {
        subviews.first?.place(at: CGPoint(x: bounds.midX, y: bounds.minY), anchor: .top, proposal: cache)
    }
}

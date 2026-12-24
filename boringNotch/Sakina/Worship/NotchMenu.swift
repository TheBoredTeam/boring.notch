import SwiftUI

struct NotchMenu<Option: Hashable>: View {
    let options: [Option]
    let selection: Option
    let title: (Option) -> String
    let choose: (Option) -> Void
    let close: () -> Void

    @State private var hoveredOption: Option?

    var body: some View {
        Color.clear
            .contentShape(Rectangle())
            .onTapGesture(perform: close)
            .accessibilityHidden(true)
            .overlay(alignment: .topLeading) {
                list
            }
    }

    private var list: some View {
        VStack(spacing: 0) {
            ForEach(options, id: \.self) { option in
                Button {
                    choose(option)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "checkmark")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(Color.prayerGold)
                            .opacity(option == selection ? 1 : 0)
                        Text(title(option))
                            .font(.system(size: 12))
                            .foregroundStyle(.white)
                    }
                    .padding(.leading, 8)
                    .padding(.trailing, 14)
                    .frame(height: 23)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        option == hoveredOption ? Color.prayerSecondary.opacity(0.26) : .clear,
                        in: RoundedRectangle(cornerRadius: 6)
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .onHover { hoveredOption = $0 ? option : nil }
                .accessibilityLabel(title(option))
                .accessibilityAddTraits(option == selection ? .isSelected : [])
            }
        }
        .padding(4)
        .fixedSize()
        .background(Color.prayerControl, in: RoundedRectangle(cornerRadius: 10))
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, close)
    }
}

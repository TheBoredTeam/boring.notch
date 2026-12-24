import SakinaKit
import SwiftUI

struct NumberField: View {
    let title: LocalizedStringKey
    @Binding var entry: NumberEntry
    var onChange: (Int) -> Void = { _ in }

    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(spacing: 6) {
            TextField(title, text: $entry.text)
                .textFieldStyle(.roundedBorder)
                .multilineTextAlignment(.center)
                .monospacedDigit()
                .frame(width: 60)
                .accessibilityLabel(title)
                .focused($isFocused)
                .onSubmit(commit)
                .onChange(of: isFocused) {
                    if !isFocused { commit() }
                }
                .onDisappear(perform: commit)
                .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { _ in
                    commit()
                }
            Stepper(title) {
                step(by: 1)
            } onDecrement: {
                step(by: -1)
            }
            .accessibilityValue(entry.text)
        }
        .labelsHidden()
    }

    private func commit() {
        if entry.commit() {
            onChange(entry.value)
        }
    }

    private func step(by amount: Int) {
        entry.step(by: amount)
        onChange(entry.value)
    }
}

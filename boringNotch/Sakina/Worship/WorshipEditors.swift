import SakinaKit
import SwiftUI

struct ExtraWorshipEditor: View {
    let title: LocalizedStringKey
    @State var name: String
    let save: (String) -> Void

    var body: some View {
        EditorSheet(title: title, canSave: name.trimmedOrNil != nil) {
            save(name)
        } fields: {
            TextField("Name", text: $name)
                .textFieldStyle(.roundedBorder)
        }
    }
}

struct DhikrEditor: View {
    static let counts = 1...1000

    @State private var text: String
    @State private var count: NumberEntry
    private let dhikr: CustomDhikr
    private let save: (CustomDhikr) -> Void

    init(dhikr: CustomDhikr, format: PrayerTimeText, save: @escaping (CustomDhikr) -> Void) {
        self.dhikr = dhikr
        self.save = save
        _text = State(initialValue: dhikr.text)
        _count = State(initialValue: NumberEntry(dhikr.count, in: Self.counts, format: format))
    }

    var body: some View {
        EditorSheet(title: dhikr.text.isEmpty ? "New dhikr" : "Edit dhikr", canSave: text.trimmedOrNil != nil) {
            count.commit()
            save(CustomDhikr(id: dhikr.id, text: text, count: count.value))
        } fields: {
            DhikrTextEditor(text: $text)
                .frame(height: 232)
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .overlay {
                    RoundedRectangle(cornerRadius: 6)
                        .strokeBorder(.separator)
                }
            LabeledContent("Count") {
                NumberField(title: "Count", entry: $count)
            }
        }
    }
}

private struct EditorSheet<Fields: View>: View {
    let title: LocalizedStringKey
    let canSave: Bool
    let save: () -> Void
    @ViewBuilder let fields: Fields

    @Environment(\.dismiss) private var dismiss
    @State private var isSaved = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title)
                .font(.headline)
            fields
                .onSubmit(saveOnce)
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)
                Button("Save", action: saveOnce)
                    .keyboardShortcut(.defaultAction)
                    .disabled(!canSave)
            }
        }
        .padding(20)
        .frame(width: 420)
    }

    private func saveOnce() {
        guard canSave, !isSaved else { return }
        isSaved = true
        save()
        dismiss()
    }
}

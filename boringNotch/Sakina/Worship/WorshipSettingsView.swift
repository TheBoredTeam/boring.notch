import Defaults
import SakinaKit
import SwiftUI

struct WorshipSettingsView: View {
    @State private var editor: WorshipEditor?
    @State private var itemToRemove: WorshipItem?
    @State private var isConfirmingRemoval = false

    private let services: WorshipServices

    init(services: WorshipServices? = nil) {
        self.services = services ?? .shared
    }

    var body: some View {
        Form {
            if !services.store.isSaving(on: services.today) {
                Section {
                    Text("Marks aren't being saved right now.")
                }
            }
            ReminderSettingsSection(text: services.timeText)
            MyDaySettingsSection(services: services, edit: { editor = $0 }, remove: { confirmRemoval(of: .extra($0)) })
            MyAdhkarSettingsSection(services: services, edit: { editor = $0 }, remove: { confirmRemoval(of: .dhikr($0)) })
        }
        .accentColor(.effectiveAccent)
        .navigationTitle("Worship")
        .sheet(item: $editor) { editor in
            switch editor {
            case .newExtra:
                ExtraWorshipEditor(title: "New extra worship", name: "", save: services.addExtra(named:))
            case .extra(let extra):
                ExtraWorshipEditor(title: "Rename extra worship", name: extra.name) {
                    services.store.renameExtra(extra.id, to: $0)
                }
            case .dhikr(let dhikr):
                DhikrEditor(dhikr: dhikr, format: services.timeText, save: services.saveDhikr)
            }
        }
        .alert(
            itemToRemove?.removalQuestion ?? Text(verbatim: ""),
            isPresented: $isConfirmingRemoval,
            presenting: itemToRemove
        ) { item in
            Button("Remove", role: .destructive) {
                remove(item)
            }
            Button("Cancel", role: .cancel) {}
        } message: { item in
            item.removalNote
        }
    }

    private func confirmRemoval(of item: WorshipItem) {
        itemToRemove = item
        isConfirmingRemoval = true
    }

    private func remove(_ item: WorshipItem) {
        switch item {
        case .extra(let extra): services.removeExtra(extra.id)
        case .dhikr(let dhikr): services.removeDhikr(dhikr.id)
        }
    }
}

private enum WorshipEditor: Identifiable {
    case newExtra
    case extra(ExtraWorship)
    case dhikr(CustomDhikr)

    var id: UUID? {
        switch self {
        case .newExtra: nil
        case .extra(let extra): extra.id
        case .dhikr(let dhikr): dhikr.id
        }
    }
}

private enum WorshipItem {
    case extra(ExtraWorship)
    case dhikr(CustomDhikr)

    var removalQuestion: Text {
        switch self {
        case .extra(let extra): Text("Remove “\(extra.name)”?")
        case .dhikr: Text("Remove this dhikr?")
        }
    }

    var removalNote: Text {
        switch self {
        case .extra:
            return Text("Past days keep it.")
        case .dhikr(let dhikr):
            let words = dhikr.text.split(whereSeparator: \.isWhitespace)
            let start = words.prefix(4).joined(separator: " ") + (words.count > 4 ? "…" : "")
            return Text(verbatim: "\(start)\n") + Text("Its text can't be brought back.")
        }
    }
}

private struct ReminderSettingsSection: View {
    @Default(.dhikrReminder) private var schedule

    let text: PrayerTimeText

    var body: some View {
        Section {
            Toggle("Dhikr reminder", isOn: $schedule.isOn)
            Group {
                Picker("Every", selection: $schedule.minutes) {
                    ForEach(ReminderSchedule.minuteChoices, id: \.self) { minutes in
                        Text(String(localized: "\(minutes) minutes", locale: text.locale)).tag(minutes)
                    }
                }
                LabeledContent("Between") {
                    HStack(spacing: 6) {
                        hourPicker("Start hour", selection: $schedule.startHour)
                        Text(String(localized: "reminderHours.and", defaultValue: "and"))
                            .foregroundStyle(schedule.isOn ? .secondary : .tertiary)
                        hourPicker("End hour", selection: $schedule.endHour)
                    }
                    .environment(\.layoutDirection, CityCatalog.layoutDirection)
                }
            }
            .disabled(!schedule.isOn)
        } header: {
            Text("Reminder")
        } footer: {
            if schedule.startHour == schedule.endHour {
                Text("The same hour twice means all day and night.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func hourPicker(_ title: LocalizedStringKey, selection: Binding<Int>) -> some View {
        Picker(title, selection: selection) {
            ForEach(0..<24, id: \.self) { hour in
                Text(text.hour(hour)).tag(hour)
            }
        }
        .labelsHidden()
        .fixedSize()
    }
}

private struct MyDaySettingsSection: View {
    @Default(.quranDailyPages) private var dailyPages
    @Default(.quranCurrentPage) private var currentPage
    @Default(.showsSunnah) private var showsSunnah
    @State private var page: NumberEntry

    private let services: WorshipServices
    private let edit: (WorshipEditor) -> Void
    private let remove: (ExtraWorship) -> Void

    init(
        services: WorshipServices, edit: @escaping (WorshipEditor) -> Void, remove: @escaping (ExtraWorship) -> Void
    ) {
        self.services = services
        self.edit = edit
        self.remove = remove
        _page = State(initialValue: NumberEntry(
            Defaults[.quranCurrentPage], in: 1...QuranPages.count, format: services.timeText
        ))
    }

    var body: some View {
        Section {
            LabeledContent("Quran") {
                HStack(spacing: 10) {
                    Text(pagesADay)
                        .monospacedDigit()
                    Stepper("Quran", value: $dailyPages, in: 1...60)
                        .labelsHidden()
                        .accessibilityValue(pagesADay)
                }
            }
            LabeledContent("Current page") {
                HStack(spacing: 10) {
                    Text(surah)
                    NumberField(title: "Current page", entry: $page) { currentPage = $0 }
                }
            }
            .onChange(of: currentPage) {
                page.show(currentPage)
            }
            Toggle("Sunnah prayers", isOn: $showsSunnah)
            LabeledContent("Extra worship") {
                RowButton(title: "Add extra worship", icon: "plus") { edit(.newExtra) }
            }
            ForEach(services.store.extras(on: services.today)) { extra in
                HStack(spacing: 12) {
                    Text(extra.name)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    RowButton(title: "Rename", icon: "pencil") { edit(.extra(extra)) }
                    RowButton(title: "Remove", icon: "trash") { remove(extra) }
                }
                .padding(.leading, 16)
                .accessibilityElement(children: .contain)
                .accessibilityLabel(extra.name)
            }
        } header: {
            Text("My day")
        }
    }

    private var pagesADay: String {
        String(localized: "\(dailyPages) pages a day", locale: services.timeText.locale)
    }

    private var surah: String {
        QuranPages.surah(onPage: currentPage).name.text(in: CityCatalog.language)
    }
}

private struct MyAdhkarSettingsSection: View {
    let services: WorshipServices
    let edit: (WorshipEditor) -> Void
    let remove: (CustomDhikr) -> Void

    var body: some View {
        let adhkar = services.store.customAdhkar(on: services.today)
        Section {
            LabeledContent("My adhkar") {
                HStack(spacing: 12) {
                    if !adhkar.isEmpty {
                        Text(String(localized: "\(adhkar.count) adhkar", locale: services.timeText.locale))
                    }
                    RowButton(title: "Add a dhikr", icon: "plus") { edit(.dhikr(CustomDhikr(text: "", count: 1))) }
                }
            }
            ForEach(Array(adhkar.enumerated()), id: \.element.id) { index, dhikr in
                HStack(spacing: 12) {
                    Text(dhikr.text)
                        .font(.dhikr(size: 14))
                        .lineLimit(3)
                        .help(dhikr.text)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .environment(\.layoutDirection, .rightToLeft)
                    Text(times(dhikr.count))
                        .foregroundStyle(.secondary)
                        .frame(minWidth: 70, alignment: .trailing)
                    Group {
                        RowButton(title: "Move up", icon: "chevron.up") { services.moveDhikr(dhikr.id, by: -1) }
                            .disabled(index == 0)
                        RowButton(title: "Move down", icon: "chevron.down") { services.moveDhikr(dhikr.id, by: 1) }
                            .disabled(index == adhkar.count - 1)
                    }
                    .accessibilityValue(services.timeText.progress(index + 1, of: adhkar.count))
                    RowButton(title: "Edit", icon: "pencil") { edit(.dhikr(dhikr)) }
                    RowButton(title: "Remove", icon: "trash") { remove(dhikr) }
                }
                .padding(.leading, 16)
                .accessibilityElement(children: .contain)
                .accessibilityLabel(dhikr.text)
            }
        } header: {
            Text("Adhkar")
        }
    }

    private func times(_ count: Int) -> String {
        let text = services.timeText
        return String(localized: "\(text.number(count)) times (\(count))", locale: text.locale)
    }
}

private struct RowButton: View {
    let title: LocalizedStringKey
    let icon: String
    let action: () -> Void

    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(title, systemImage: icon, action: action)
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            .foregroundStyle(isEnabled ? .secondary : .quaternary)
            .help(title)
    }
}

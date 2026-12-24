import Foundation
import SwiftData

typealias WorshipSchema = WorshipSchemaV1

enum WorshipSchemaV1: VersionedSchema {
    static let versionIdentifier = Schema.Version(1, 0, 0)

    static var models: [any PersistentModel.Type] {
        [DayRecord.self, ExtraWorshipRecord.self, CustomDhikrRecord.self]
    }

    @Model final class DayRecord {
        @Attribute(.unique) var day: String
        var prayers: [String] = []
        var sunnah: [String] = []
        var extras: [String] = []
        var quranPages: Int = 0
        var tasbeeh: Data?
        var adhkarCounts: Data?

        init(day: String) {
            self.day = day
        }
    }

    @Model final class ExtraWorshipRecord {
        @Attribute(.unique) var id: UUID
        var name: String
        var position: Int
        var addedOn: String
        var hiddenFrom: String?

        init(_ entry: ListEntry<ExtraWorship>) {
            id = entry.item.id
            name = entry.item.name
            position = entry.position
            addedOn = entry.addedOn
            hiddenFrom = entry.hiddenFrom
        }
    }

    @Model final class CustomDhikrRecord {
        @Attribute(.unique) var id: UUID
        var text: String
        var count: Int
        var position: Int
        var addedOn: String
        var hiddenFrom: String?

        init(_ entry: ListEntry<CustomDhikr>) {
            id = entry.item.id
            text = entry.item.text
            count = entry.item.count
            position = entry.position
            addedOn = entry.addedOn
            hiddenFrom = entry.hiddenFrom
        }
    }
}

struct DayMarks {
    var prayers: [String] = []
    var sunnah: [String] = []
    var extras: [String] = []
    var quranPages = 0
    var tasbeeh: Data?
    var adhkarCounts: Data?
}

struct ListEntry<Item> {
    var item: Item
    var position: Int
    let addedOn: String
    var hiddenFrom: String?

    func isVisible(on day: WorshipDay) -> Bool {
        hiddenFrom.map { day.id < $0 } ?? true
    }

    mutating func hide(from day: WorshipDay) {
        hiddenFrom = min(hiddenFrom ?? day.id, day.id)
    }
}

protocol ListRecord: PersistentModel where ID == UUID {
    associatedtype Item: Identifiable where Item.ID == UUID
    var entry: ListEntry<Item> { get set }
    init(_ entry: ListEntry<Item>)
}

extension WorshipSchema.DayRecord {
    var marks: DayMarks {
        get {
            DayMarks(
                prayers: prayers, sunnah: sunnah, extras: extras,
                quranPages: quranPages, tasbeeh: tasbeeh, adhkarCounts: adhkarCounts
            )
        }
        set {
            prayers = newValue.prayers
            sunnah = newValue.sunnah
            extras = newValue.extras
            quranPages = newValue.quranPages
            tasbeeh = newValue.tasbeeh
            adhkarCounts = newValue.adhkarCounts
        }
    }
}

extension WorshipSchema.ExtraWorshipRecord: ListRecord {
    var entry: ListEntry<ExtraWorship> {
        get {
            ListEntry(
                item: ExtraWorship(id: id, name: name),
                position: position, addedOn: addedOn, hiddenFrom: hiddenFrom
            )
        }
        set {
            name = newValue.item.name
            position = newValue.position
            hiddenFrom = newValue.hiddenFrom
        }
    }
}

extension WorshipSchema.CustomDhikrRecord: ListRecord {
    var entry: ListEntry<CustomDhikr> {
        get {
            ListEntry(
                item: CustomDhikr(id: id, text: text, count: count),
                position: position, addedOn: addedOn, hiddenFrom: hiddenFrom
            )
        }
        set {
            text = newValue.item.text
            count = newValue.item.count
            position = newValue.position
            hiddenFrom = newValue.hiddenFrom
        }
    }
}

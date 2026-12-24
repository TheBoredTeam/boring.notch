import CoreData
import Foundation
import SQLite3
import SwiftData
import Testing
@testable import SakinaKit

@MainActor
final class WorshipStoreTests {
    private let folder = FileManager.default.temporaryDirectory
        .appending(path: "WorshipStoreTests-\(UUID().uuidString)")
    private let yesterday = WorshipDay(id: "2027-01-14")
    private let today = WorshipDay(id: "2027-01-15")
    private let tomorrow = WorshipDay(id: "2027-01-16")

    private var url: URL { folder.appending(path: "Sakina/Worship.store") }

    deinit {
        try? FileManager.default.removeItem(at: folder)
    }

    @Test func marksSurviveReopening() throws {
        let dhikr = CustomDhikr(text: "سبحان الله", count: 100)
        var tasbeeh = Tasbeeh(target: .hundred)
        tasbeeh.tap()
        tasbeeh.reset()
        tasbeeh.tap()

        let store = WorshipStore(url: url)
        store.toggle(.fajr, on: today)
        store.toggle(.isha, on: today)
        store.toggle(.witr, on: today)
        store.addExtra(name: "Charity", on: today)
        let extra = try #require(store.extras(on: today).first)
        store.toggle(extra: extra.id, on: today)
        store.setQuranPages(7, on: today)
        store.setTasbeeh(tasbeeh, on: today)
        store.setCounts(["m1": 2], in: .morning, after: nil, on: today)
        store.saveCustomDhikr(dhikr, on: today)
        #expect(store.isSaving)

        let reopened = WorshipStore(url: url)
        #expect(reopened.isSaving)
        #expect(reopened.summary(of: today) == DaySummary(
            prayers: [.fajr, .isha], sunnah: [.witr], extras: [extra.id], quranPages: 7, tasbeeh: tasbeeh
        ))
        #expect(reopened.counts(in: .morning, after: nil, on: today) == ["m1": 2])
        #expect(reopened.extras(on: today) == [extra])
        #expect(reopened.customAdhkar(on: today) == [dhikr])
        #expect(reopened.summary(of: yesterday) == DaySummary())
    }

    @Test func togglingTwiceClearsTheMark() {
        let store = WorshipStore(url: url)
        let extra = UUID()
        store.toggle(.asr, on: today)
        store.toggle(.fajr, on: today)
        store.toggle(.duha, on: today)
        store.toggle(extra: extra, on: today)
        #expect(store.summary(of: today) == DaySummary(
            prayers: [.asr, .fajr], sunnah: [.duha], extras: [extra]
        ))
        store.toggle(.asr, on: today)
        store.toggle(.duha, on: today)
        store.toggle(extra: extra, on: today)
        #expect(store.summary(of: today) == DaySummary(prayers: [.fajr]))
        #expect(WorshipStore(url: url).summary(of: today) == DaySummary(prayers: [.fajr]))
    }

    @Test func aMarkAtHalfPastMidnightBelongsToYesterday() throws {
        let zone = try #require(TimeZone(identifier: "Africa/Cairo"))
        let clock = clock(latitude: 30.0444, longitude: 31.2357, zone: zone, preset: .egypt)
        let halfPastMidnight = try date(2027, 1, 15, 0, 30, in: zone)
        let store = WorshipStore(url: url)
        store.toggle(.isha, on: clock.day(at: halfPastMidnight))
        #expect(store.summary(of: yesterday).prayers == [.isha])
        #expect(store.summary(of: today).prayers.isEmpty)
        let noon = try date(2027, 1, 15, 12, 0, in: zone)
        #expect(store.summary(of: clock.day(at: noon)).prayers.isEmpty)
    }

    @Test func marksStayWhenTheLocationChanges() throws {
        let cairoZone = try #require(TimeZone(identifier: "Africa/Cairo"))
        let makkahZone = try #require(TimeZone(identifier: "Asia/Riyadh"))
        let cairo = clock(latitude: 30.0444, longitude: 31.2357, zone: cairoZone, preset: .egypt)
        let makkah = clock(latitude: 21.4225, longitude: 39.8262, zone: makkahZone, preset: .saudi)
        let noon = try date(2027, 1, 15, 12, 0, in: cairoZone)
        let store = WorshipStore(url: url)
        store.toggle(.fajr, on: cairo.day(at: noon))
        #expect(store.summary(of: makkah.day(at: noon)).prayers == [.fajr])
        store.toggle(.dhuhr, on: makkah.day(at: noon.addingTimeInterval(3600)))
        #expect(store.summary(of: today).prayers == [.fajr, .dhuhr])
    }

    @Test func removingAnExtraKeepsPastDays() throws {
        let store = WorshipStore(url: url)
        store.addExtra(name: "Charity", on: yesterday)
        store.addExtra(name: "Fasting", on: yesterday)
        let charity = try #require(store.extras(on: yesterday).first)
        store.toggle(extra: charity.id, on: yesterday)
        store.removeExtra(charity.id, from: today)

        #expect(store.extras(on: yesterday).map(\.name) == ["Charity", "Fasting"])
        #expect(store.summary(of: yesterday).extras == [charity.id])
        #expect(store.extras(on: today).map(\.name) == ["Fasting"])
        #expect(store.extras(on: WorshipDay(id: "2027-01-13")).map(\.name) == ["Charity", "Fasting"])

        store.removeExtra(charity.id, from: tomorrow)
        #expect(store.extras(on: today).map(\.name) == ["Fasting"])
        #expect(WorshipStore(url: url).extras(on: yesterday).map(\.name) == ["Charity", "Fasting"])
    }

    @Test func removingADhikrKeepsPastDays() {
        let store = WorshipStore(url: url)
        let dhikr = CustomDhikr(text: "سبحان الله", count: 33)
        store.saveCustomDhikr(dhikr, on: yesterday)
        store.removeCustomDhikr(dhikr.id, from: today)
        #expect(store.customAdhkar(on: yesterday) == [dhikr])
        #expect(store.customAdhkar(on: today).isEmpty)
    }

    @Test func whatIsAddedAfterMidnightStaysWhenACityMovesTheDayBack() throws {
        let zone = try #require(TimeZone(identifier: "Africa/Cairo"))
        let halfPastMidnight = try date(2027, 1, 15, 0, 30, in: zone)
        let before = WorshipClock(scheduler: nil, timeZone: zone).day(at: halfPastMidnight)
        let after = clock(latitude: 30.0444, longitude: 31.2357, zone: zone, preset: .egypt).day(at: halfPastMidnight)
        #expect(before == today)
        #expect(after == yesterday)

        let store = WorshipStore(url: url)
        store.saveCustomDhikr(CustomDhikr(text: "A", count: 1), on: yesterday)
        store.addExtra(name: "Charity", on: before)
        let added = CustomDhikr(text: "B", count: 3)
        store.saveCustomDhikr(added, on: before)
        #expect(store.extras(on: after).map(\.name) == ["Charity"])
        #expect(letters(on: after, in: store) == "AB")

        store.moveCustomDhikr(added.id, by: -1, on: after)
        #expect(letters(on: after, in: store) == "BA")
        let reopened = WorshipStore(url: url)
        #expect(reopened.extras(on: after).map(\.name) == ["Charity"])
        #expect(letters(on: after, in: reopened) == "BA")
        let saved = try context(for: WorshipSchemaV1.self).fetch(FetchDescriptor<WorshipSchemaV1.CustomDhikrRecord>())
        #expect(saved.first { $0.text == "B" }?.addedOn == before.id)

        store.removeCustomDhikr(added.id, from: tomorrow)
        #expect(letters(on: after, in: store) == "BA")
        #expect(letters(on: tomorrow, in: store) == "A")
    }

    @Test func afterPrayerCountsStartAgainAtTheNextPrayer() {
        let store = WorshipStore(url: url)
        store.setCounts(["p1": 3], in: .afterPrayer, after: .dhuhr, on: today)
        #expect(store.counts(in: .afterPrayer, after: .dhuhr, on: today) == ["p1": 3])
        #expect(store.counts(in: .afterPrayer, after: .asr, on: today).isEmpty)
        #expect(store.counts(in: .afterPrayer, after: .dhuhr, on: tomorrow).isEmpty)
        store.setCounts(["p1": 1], in: .afterPrayer, after: .asr, on: today)
        #expect(store.counts(in: .afterPrayer, after: .dhuhr, on: today) == ["p1": 3])
    }

    @Test func otherSetsKeepTheirCountsAllDay() {
        let store = WorshipStore(url: url)
        store.setCounts(["e1": 3], in: .evening, after: .maghrib, on: today)
        store.setCounts(["m1": 1], in: .morning, after: nil, on: today)
        #expect(store.counts(in: .evening, after: .isha, on: today) == ["e1": 3])
        store.setCounts([:], in: .evening, after: nil, on: today)
        #expect(store.counts(in: .evening, after: .isha, on: today).isEmpty)
        #expect(store.counts(in: .morning, after: .isha, on: today) == ["m1": 1])
    }

    @Test func customAdhkarKeepTheirOrder() {
        let store = WorshipStore(url: url)
        let adhkar = (1...4).map { CustomDhikr(text: "ذكر \($0)", count: $0) }
        for dhikr in adhkar { store.saveCustomDhikr(dhikr, on: yesterday) }
        #expect(store.customAdhkar(on: yesterday) == adhkar)

        store.removeCustomDhikr(adhkar[1].id, from: today)
        store.moveCustomDhikr(adhkar[3].id, by: -2, on: today)
        #expect(store.customAdhkar(on: today).map(\.id) == [adhkar[3].id, adhkar[0].id, adhkar[2].id])

        var edited = adhkar[0]
        edited.text = " ذكر جديد\n"
        edited.count = 10
        store.saveCustomDhikr(edited, on: today)
        edited.text = "ذكر جديد"
        #expect(store.customAdhkar(on: today) == [adhkar[3], edited, adhkar[2]])
        #expect(WorshipStore(url: url).customAdhkar(on: today) == [adhkar[3], edited, adhkar[2]])
        #expect(store.customAdhkar(on: yesterday).count == 4)
    }

    @Test(arguments: [
        ("A", 1, "BACD"), ("B", -1, "BACD"), ("C", 1, "ABDC"), ("D", -1, "ABDC"), ("A", 3, "BCDA"), ("D", -3, "DABC"),
        ("A", -1, "ABCD"), ("D", 1, "ABCD"), ("B", 0, "ABCD"), ("B", 9, "ABCD"), ("X", 1, "ABCD"),
    ])
    func aDhikrMovesByPlaces(name: String, places: Int, expected: String) {
        let store = WorshipStore(url: url)
        let adhkar = lettered(on: today, in: store)
        store.moveCustomDhikr(adhkar[name]?.id ?? UUID(), by: places, on: today)
        #expect(letters(on: today, in: store) == expected)
        #expect(letters(on: today, in: WorshipStore(url: url)) == expected)
    }

    @Test(arguments: [("A", "CBD", "CDB", "ACDB"), ("B", "ACD", "ADC", "ADBC")])
    func aMoveCountsTheAdhkarOfItsOwnDay(removed: String, after: String, moved: String, before: String) throws {
        let store = WorshipStore(url: url)
        let adhkar = lettered(on: yesterday, in: store)
        store.removeCustomDhikr(try #require(adhkar[removed]).id, from: today)

        store.moveCustomDhikr(try #require(adhkar["C"]).id, by: -1, on: yesterday)
        #expect(letters(on: yesterday, in: store) == "ACBD")
        #expect(letters(on: today, in: store) == after)

        store.moveCustomDhikr(try #require(adhkar["D"]).id, by: -1, on: today)
        #expect(letters(on: today, in: store) == moved)
        #expect(letters(on: yesterday, in: store) == before)
        #expect(letters(on: yesterday, in: WorshipStore(url: url)) == before)
    }

    @Test func aDhikrThatIsNotShownThatDayDoesNotMove() throws {
        let store = WorshipStore(url: url)
        let adhkar = lettered(on: yesterday, in: store)
        let removed = try #require(adhkar["B"]).id
        store.removeCustomDhikr(removed, from: today)
        store.moveCustomDhikr(removed, by: 1, on: today)
        #expect(letters(on: today, in: store) == "ACD")
        #expect(letters(on: yesterday, in: store) == "ABCD")
    }

    private func lettered(on day: WorshipDay, in store: WorshipStore) -> [String: CustomDhikr] {
        let adhkar = ["A", "B", "C", "D"].map { CustomDhikr(text: $0, count: 1) }
        for dhikr in adhkar { store.saveCustomDhikr(dhikr, on: day) }
        return Dictionary(uniqueKeysWithValues: adhkar.map { ($0.text, $0) })
    }

    private func letters(on day: WorshipDay, in store: WorshipStore) -> String {
        store.customAdhkar(on: day).map(\.text).joined()
    }

    @Test(arguments: [BrokenFile.notADatabase, .cutInHalf])
    func aBrokenFileIsLeftUntouched(kind: BrokenFile) throws {
        try breakFile(as: kind)
        let neighbour = url.deletingLastPathComponent().appending(path: "Worship.store.backup")
        try Data("kept".utf8).write(to: neighbour)
        let before = try Data(contentsOf: url)
        let namesBefore = try fileNames()

        let store = WorshipStore(url: url)
        #expect(!store.isSaving)
        store.toggle(.fajr, on: today)
        store.addExtra(name: "Charity", on: today)
        #expect(store.summary(of: today).prayers == [.fajr])
        #expect(store.extras(on: today).map(\.name) == ["Charity"])
        #expect(!store.isSaving)

        #expect(try Data(contentsOf: url) == before)
        #expect(try Data(contentsOf: neighbour) == Data("kept".utf8))
        #expect(try fileNames().isSuperset(of: namesBefore))
    }

    @Test func aFileFromANewerVersionIsLeftUntouched() throws {
        try writeNewerFile()
        let before = try Data(contentsOf: url)
        let namesBefore = try fileNames()

        let store = WorshipStore(url: url)
        #expect(!store.isSaving)
        store.toggle(.fajr, on: today)
        #expect(store.summary(of: today).prayers == [.fajr])

        #expect(try Data(contentsOf: url) == before)
        #expect(try fileNames().isSuperset(of: namesBefore))
        let newer = try context(for: NewerSchema.self)
        #expect(try newer.fetch(FetchDescriptor<NewerSchema.DayRecord>()).map(\.mood) == ["calm"])
    }

    @Test(arguments: ["0.9.0", "1", "1.0", "1.0.0", "", "Version(1, 0, 0)"])
    func aFileThatIsNotClearlyNewerKeepsItsMarks(label: String) throws {
        try writeFile(labelled: label)
        do {
            let store = WorshipStore(url: url)
            #expect(store.isSaving)
            #expect(store.summary(of: today).prayers == [.fajr])
            store.toggle(.dhuhr, on: today)
            #expect(store.isSaving)
        }
        let reopened = WorshipStore(url: url)
        #expect(reopened.isSaving)
        #expect(reopened.summary(of: today).prayers == [.fajr, .dhuhr])
    }

    @Test(arguments: ["1.0.1", "1.1.0", "2.0.0", "10.0.0"])
    func aFileWithAHigherVersionIsLeftUntouched(label: String) throws {
        try writeFile(labelled: label)
        let before = try Data(contentsOf: url)
        let namesBefore = try fileNames()

        let store = WorshipStore(url: url)
        #expect(!store.isSaving)
        store.toggle(.dhuhr, on: today)
        #expect(store.summary(of: today).prayers == [.dhuhr])
        #expect(!store.isSaving)

        #expect(try Data(contentsOf: url) == before)
        #expect(try fileNames().isSuperset(of: namesBefore))
        #expect(try versionLabels() == [label])
    }

    @Test func aFolderThatCannotBeMadeKeepsMarksForTheSession() throws {
        try Data("a file".utf8).write(to: folder)
        let store = WorshipStore(url: url)
        #expect(!store.isSaving)
        #expect(!store.isSaving(on: today))
        store.toggle(.fajr, on: today)
        #expect(store.summary(of: today).prayers == [.fajr])
        #expect(try Data(contentsOf: folder) == Data("a file".utf8))
    }

    @Test func aFailedSaveKeepsTheChangeUntilTheNextOne() throws {
        let store = WorshipStore(url: url)
        store.toggle(.fajr, on: yesterday)
        #expect(store.isSaving)

        try run("ALTER TABLE ATRANSACTION RENAME TO AHIDDEN")
        store.toggle(.dhuhr, on: yesterday)
        store.toggle(.asr, on: today)
        store.addExtra(name: "Charity", on: today)
        let extra = try #require(store.extras(on: today).first)
        store.renameExtra(extra.id, to: "Fasting")
        #expect(!store.isSaving)
        #expect(store.summary(of: yesterday).prayers == [.fajr, .dhuhr])
        #expect(store.summary(of: today).prayers == [.asr])
        #expect(store.extras(on: today).map(\.name) == ["Fasting"])

        try run("ALTER TABLE AHIDDEN RENAME TO ATRANSACTION")
        store.toggle(.maghrib, on: today)
        #expect(store.isSaving)
        let reopened = WorshipStore(url: url)
        #expect(reopened.summary(of: yesterday).prayers == [.fajr, .dhuhr])
        #expect(reopened.summary(of: today).prayers == [.asr, .maghrib])
        #expect(reopened.extras(on: today).map(\.name) == ["Fasting"])
    }

    @Test func aMarkAfterAFailedFirstSaveReachesTheFile() throws {
        let store = WorshipStore(url: url)
        let days = (10...29).map { WorshipDay(id: "2027-01-\($0)") }
        for day in days {
            try run("ALTER TABLE ATRANSACTION RENAME TO AHIDDEN")
            store.toggle(.fajr, on: day)
            #expect(!store.isSaving)
            try run("ALTER TABLE AHIDDEN RENAME TO ATRANSACTION")
            store.toggle(.dhuhr, on: day)
            #expect(store.isSaving)
        }
        let reopened = WorshipStore(url: url)
        #expect(days.filter { reopened.summary(of: $0).prayers != [.fajr, .dhuhr] }.isEmpty)
    }

    @Test func aDayThatCannotBeReadIsNotOverwritten() throws {
        do {
            let store = WorshipStore(url: url)
            store.toggle(.fajr, on: today)
        }
        let store = WorshipStore(url: url)
        try run("ALTER TABLE ZDAYRECORD RENAME TO ZHIDDEN")
        store.toggle(.dhuhr, on: today)
        #expect(!store.isSaving(on: today))
        try run("ALTER TABLE ZHIDDEN RENAME TO ZDAYRECORD")
        store.toggle(.asr, on: today)
        #expect(store.isSaving(on: today))
        #expect(WorshipStore(url: url).summary(of: today).prayers == [.fajr, .asr])
    }

    @Test func aDayThatCannotBeReadIsReportedUntilItCan() throws {
        do {
            let store = WorshipStore(url: url)
            store.toggle(.fajr, on: today)
        }
        let store = WorshipStore(url: url)
        try run("ALTER TABLE ZDAYRECORD RENAME TO ZHIDDEN")
        #expect(!store.isSaving(on: today))
        #expect(store.summary(of: today) == DaySummary())

        store.addExtra(name: "Charity", on: today)
        #expect(WorshipStore(url: url).extras(on: today).map(\.name) == ["Charity"])
        #expect(!store.isSaving(on: today))

        store.toggle(.dhuhr, on: today)
        store.setQuranPages(4, on: today)
        #expect(!store.isSaving(on: today))
        store.addExtra(name: "Fasting", on: today)
        #expect(!store.isSaving(on: today))
        store.toggle(.dhuhr, on: today)

        try run("ALTER TABLE ZHIDDEN RENAME TO ZDAYRECORD")
        #expect(store.isSaving(on: today))
        #expect(store.summary(of: today) == DaySummary(prayers: [.fajr]))
        store.addExtra(name: "Visiting", on: today)
        let saved = try context(for: WorshipSchemaV1.self).fetch(FetchDescriptor<WorshipSchemaV1.DayRecord>())
        #expect(saved.map(\.day) == [today.id])
        #expect(saved.map(\.prayers) == [["fajr"]])
        #expect(saved.map(\.quranPages) == [0])
    }

    @Test func aDayWhoseMarksDoNotReachTheFileIsReported() throws {
        let store = WorshipStore(url: url)
        #expect(store.isSaving(on: today))
        try run("ALTER TABLE ATRANSACTION RENAME TO AHIDDEN")
        #expect(store.isSaving(on: today))
        store.toggle(.fajr, on: today)
        #expect(!store.isSaving(on: today))
        try run("ALTER TABLE AHIDDEN RENAME TO ATRANSACTION")
        store.toggle(.dhuhr, on: today)
        #expect(store.isSaving(on: today))
    }

    @Test(arguments: ["ZADHKARCOUNTS", "ZTASBEEH"])
    func countsThatCannotBeReadAreNotOverwritten(column: String) throws {
        do {
            let store = WorshipStore(url: url)
            store.toggle(.fajr, on: today)
            store.setCounts(["a": 1], in: .morning, after: nil, on: today)
            store.setTasbeeh(tasbeeh(taps: 5), on: today)
        }
        try run("UPDATE ZDAYRECORD SET \(column) = x'00FF'")
        let store = WorshipStore(url: url)
        store.setCounts(["b": 2], in: .evening, after: nil, on: today)
        let countsSaved = store.isSaving(on: today)
        store.setTasbeeh(tasbeeh(taps: 6), on: today)
        let tasbeehSaved = store.isSaving(on: today)
        #expect(countsSaved == (column != "ZADHKARCOUNTS"))
        #expect(tasbeehSaved == (column != "ZTASBEEH"))
        #expect(try text("SELECT hex(\(column)) FROM ZDAYRECORD") == "00FF")

        store.toggle(.dhuhr, on: today)
        #expect(store.isSaving(on: today))
        #expect(WorshipStore(url: url).summary(of: today).prayers == [.fajr, .dhuhr])
        #expect(try text("SELECT hex(\(column)) FROM ZDAYRECORD") == "00FF")
    }

    @Test func aPhraseIsNotChosenOnADayThatCannotBeRead() throws {
        let old = TasbeehChoice(savedPhrase: AdhkarLibrary.tasbeehPhrases[0], target: .thirtyThree)
        let new = TasbeehChoice(savedPhrase: AdhkarLibrary.tasbeehPhrases[1], target: .thirtyThree)
        do {
            let store = WorshipStore(url: url)
            store.setTasbeeh(tasbeeh(taps: 20), on: today)
        }
        let store = WorshipStore(url: url)
        try run("ALTER TABLE ZDAYRECORD RENAME TO ZHIDDEN")
        #expect(!store.chooseTasbeeh(new, over: old, on: today))
        try run("ALTER TABLE ZHIDDEN RENAME TO ZDAYRECORD")
        #expect(store.tasbeeh(on: today, target: .thirtyThree).count == 20)
        #expect(store.chooseTasbeeh(new, over: old, on: today))
        #expect(store.tasbeeh(on: today, target: .thirtyThree).count == 0)
        #expect(store.tasbeeh(on: today, target: .thirtyThree).total == 20)
    }

    @Test func readingADayThatCannotBeReadChangesNothingObserved() throws {
        let store = WorshipStore(url: url)
        try run("ALTER TABLE ZDAYRECORD RENAME TO ZHIDDEN")
        #expect(!notifies { store.isSaving(on: today) } when: {
            _ = store.isSaving(on: today)
            _ = store.summary(of: today)
            _ = store.counts(in: .morning, after: nil, on: today)
        })
        #expect(notifies { store.isSaving(on: today) } when: { store.toggle(.fajr, on: today) })
    }

    @Test func aDayAlreadyShownKeepsWorkingWhenTheFileGoesBad() throws {
        let store = WorshipStore(url: url)
        store.toggle(.fajr, on: today)
        try run("ALTER TABLE ZDAYRECORD RENAME TO ZHIDDEN")
        store.toggle(.dhuhr, on: today)
        #expect(!store.isSaving)
        #expect(store.summary(of: today).prayers == [.fajr, .dhuhr])
        try run("ALTER TABLE ZHIDDEN RENAME TO ZDAYRECORD")
        store.toggle(.asr, on: today)
        #expect(store.isSaving)
        #expect(WorshipStore(url: url).summary(of: today).prayers == [.fajr, .dhuhr, .asr])
    }

    @Test func readingADayDoesNotCreateARecord() throws {
        let store = WorshipStore(url: url)
        #expect(store.summary(of: today) == DaySummary())
        #expect(store.summary(of: today).tasbeeh == Tasbeeh(target: .thirtyThree))
        #expect(store.counts(in: .morning, after: nil, on: today).isEmpty)
        store.toggle(.fajr, on: yesterday)
        let days = try context(for: WorshipSchemaV1.self).fetch(FetchDescriptor<WorshipSchemaV1.DayRecord>())
        #expect(days.map(\.day) == [yesterday.id])
    }

    @Test func unknownMarksSurviveOtherChanges() throws {
        do {
            let store = WorshipStore(url: url)
            store.toggle(.fajr, on: today)
        }
        do {
            let context = try context(for: WorshipSchemaV1.self)
            let record = try #require(try context.fetch(FetchDescriptor<WorshipSchemaV1.DayRecord>()).first)
            record.prayers.append("tahajjud")
            record.sunnah = ["tarawih"]
            record.extras = ["not-an-id"]
            record.adhkarCounts = Data(#"{"travel":{"t1":4}}"#.utf8)
            record.tasbeeh = Data(#"{"target":500,"count":9,"total":9}"#.utf8)
            try context.save()
        }
        let store = WorshipStore(url: url)
        #expect(store.summary(of: today) == DaySummary(prayers: [.fajr]))
        store.toggle(.fajr, on: today)
        store.toggle(.dhuhr, on: today)
        store.toggle(.witr, on: today)
        store.toggle(extra: UUID(), on: today)
        store.setCounts(["m1": 1], in: .morning, after: nil, on: today)
        #expect(store.isSaving)

        let saved = try context(for: WorshipSchemaV1.self).fetch(FetchDescriptor<WorshipSchemaV1.DayRecord>())
        let record = try #require(saved.first)
        #expect(Set(record.prayers) == ["tahajjud", "dhuhr"])
        #expect(Set(record.sunnah) == ["tarawih", "witr"])
        #expect(record.extras.contains("not-an-id"))
        let counts = try JSONDecoder().decode([String: [String: Int]].self, from: #require(record.adhkarCounts))
        #expect(counts == ["travel": ["t1": 4], "morning": ["m1": 1]])
        #expect(record.tasbeeh == Data(#"{"target":500,"count":9,"total":9}"#.utf8))
    }

    @Test func blankNamesAndTextsAreNotSaved() throws {
        let store = WorshipStore(url: url)
        for blank in ["", "  ", "\n\t"] {
            store.addExtra(name: blank, on: today)
            store.saveCustomDhikr(CustomDhikr(text: blank, count: 3), on: today)
        }
        #expect(store.extras(on: today).isEmpty)
        #expect(store.customAdhkar(on: today).isEmpty)

        store.addExtra(name: "  Charity ", on: today)
        let extra = try #require(store.extras(on: today).first)
        #expect(extra.name == "Charity")
        store.renameExtra(extra.id, to: "  ")
        #expect(store.extras(on: today).map(\.name) == ["Charity"])
        store.renameExtra(extra.id, to: " Fasting\n")
        #expect(store.extras(on: today) == [ExtraWorship(id: extra.id, name: "Fasting")])

        let dhikr = CustomDhikr(text: "سبحان الله", count: 33)
        store.saveCustomDhikr(dhikr, on: today)
        store.saveCustomDhikr(CustomDhikr(id: dhikr.id, text: " ", count: 5), on: today)
        #expect(store.customAdhkar(on: today) == [dhikr])
    }

    @Test func negativeQuranPagesAreStoredAsZero() {
        let store = WorshipStore(url: url)
        store.setQuranPages(3, on: today)
        #expect(store.summary(of: today).quranPages == 3)
        store.setQuranPages(-2, on: today)
        #expect(store.summary(of: today).quranPages == 0)
    }

    @Test func sunnahPrayersKnowTheirRakaat() {
        #expect(SunnahPrayer.allCases.map(\.rakaat) == [2, 4, 2, 2, 2, nil, nil])
    }

    @Test func changesReachWhoeverReadThem() throws {
        let store = WorshipStore(url: url)
        let dhikr = CustomDhikr(text: "سبحان الله", count: 33)

        #expect(notifies { store.summary(of: today) } when: { store.toggle(.fajr, on: today) })
        #expect(notifies { store.summary(of: today) } when: { store.setQuranPages(2, on: today) })
        #expect(notifies { store.counts(in: .mine, after: nil, on: today) } when: {
            store.setCounts(["a": 1], in: .mine, after: nil, on: today)
        })
        #expect(notifies { store.extras(on: today) } when: { store.addExtra(name: "Charity", on: today) })
        let extra = try #require(store.extras(on: today).first)
        #expect(notifies { store.extras(on: today) } when: { store.renameExtra(extra.id, to: "Fasting") })
        #expect(notifies { store.extras(on: today) } when: { store.removeExtra(extra.id, from: today) })
        #expect(notifies { store.customAdhkar(on: today) } when: { store.saveCustomDhikr(dhikr, on: today) })
        store.saveCustomDhikr(CustomDhikr(text: "الحمد لله", count: 33), on: today)
        #expect(notifies { store.customAdhkar(on: today) } when: {
            store.moveCustomDhikr(dhikr.id, by: 1, on: today)
        })
        #expect(notifies { store.customAdhkar(on: today) } when: { store.removeCustomDhikr(dhikr.id, from: today) })

        try run("ALTER TABLE ATRANSACTION RENAME TO AHIDDEN")
        #expect(notifies { store.isSaving } when: { store.toggle(.asr, on: today) })
        #expect(notifies { store.summary(of: tomorrow) } when: { store.toggle(.fajr, on: tomorrow) })
    }

    private func notifies<Value>(_ read: () -> Value, when change: () -> Void) -> Bool {
        let flag = Flag()
        withObservationTracking { _ = read() } onChange: { flag.isRaised = true }
        change()
        return flag.isRaised
    }

    private func clock(
        latitude: Double, longitude: Double, zone: TimeZone, preset: PrayerMethodPreset
    ) -> WorshipClock {
        WorshipClock(
            scheduler: PrayerScheduler(
                location: PrayerLocation(
                    latitude: latitude, longitude: longitude,
                    timeZoneID: zone.identifier, countryCode: nil, displayName: zone.identifier
                ),
                settings: PrayerSettings(preset: preset)
            ),
            timeZone: zone
        )
    }

    private func date(
        _ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int, in zone: TimeZone
    ) throws -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        return try #require(calendar.date(from: DateComponents(
            year: year, month: month, day: day, hour: hour, minute: minute
        )))
    }

    private func fileNames() throws -> Set<String> {
        try Set(FileManager.default.contentsOfDirectory(atPath: url.deletingLastPathComponent().path))
    }

    private func breakFile(as kind: BrokenFile) throws {
        try makeFolder()
        switch kind {
        case .notADatabase:
            try Data("not a database".utf8).write(to: url)
        case .cutInHalf:
            do {
                let store = WorshipStore(url: url)
                for day in 1...28 { store.toggle(.fajr, on: WorshipDay(id: "2027-01-\(day)")) }
            }
            try run("PRAGMA wal_checkpoint(TRUNCATE)")
            let whole = try Data(contentsOf: url)
            try whole.prefix(whole.count / 2).write(to: url)
        }
    }

    private func writeNewerFile() throws {
        try makeFolder()
        do {
            let context = try context(for: NewerSchema.self)
            context.insert(NewerSchema.DayRecord(day: today.id, mood: "calm"))
            try context.save()
        }
        try run("PRAGMA wal_checkpoint(TRUNCATE)")
    }

    private func writeFile(labelled label: String) throws {
        do {
            let store = WorshipStore(url: url)
            store.toggle(.fajr, on: today)
        }
        var metadata = try NSPersistentStoreCoordinator.metadataForPersistentStore(type: .sqlite, at: url)
        metadata[NSStoreModelVersionIdentifiersKey] = [label]
        try NSPersistentStoreCoordinator.setMetadata(metadata, type: .sqlite, at: url)
        try #require(try versionLabels() == [label])
        try run("PRAGMA wal_checkpoint(TRUNCATE)")
    }

    private func versionLabels() throws -> [String]? {
        try NSPersistentStoreCoordinator
            .metadataForPersistentStore(type: .sqlite, at: url)[NSStoreModelVersionIdentifiersKey] as? [String]
    }

    private func makeFolder() throws {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true
        )
    }

    private func context<Version: VersionedSchema>(for version: Version.Type) throws -> ModelContext {
        let schema = Schema(versionedSchema: version)
        return ModelContext(try ModelContainer(
            for: schema, configurations: ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)
        ))
    }

    private func tasbeeh(taps: Int) -> Tasbeeh {
        var tasbeeh = Tasbeeh(target: .thirtyThree)
        for _ in 0..<taps { tasbeeh.tap() }
        return tasbeeh
    }

    private func text(_ query: String) throws -> String {
        var database: OpaquePointer?
        var statement: OpaquePointer?
        defer {
            sqlite3_finalize(statement)
            sqlite3_close(database)
        }
        try #require(sqlite3_open(url.path, &database) == SQLITE_OK)
        sqlite3_busy_timeout(database, 10_000)
        try #require(sqlite3_prepare_v2(database, query, -1, &statement, nil) == SQLITE_OK)
        try #require(sqlite3_step(statement) == SQLITE_ROW)
        return String(cString: try #require(sqlite3_column_text(statement, 0)))
    }

    private func run(_ sql: String) throws {
        var database: OpaquePointer?
        defer { sqlite3_close(database) }
        try #require(sqlite3_open(url.path, &database) == SQLITE_OK)
        sqlite3_busy_timeout(database, 10_000)
        try #require(sqlite3_exec(database, sql, nil, nil, nil) == SQLITE_OK)
    }
}

enum BrokenFile: Sendable {
    case notADatabase, cutInHalf
}

private final class Flag: @unchecked Sendable {
    var isRaised = false
}

private enum NewerSchema: VersionedSchema {
    static let versionIdentifier = Schema.Version(2, 0, 0)

    static var models: [any PersistentModel.Type] { [DayRecord.self] }

    @Model final class DayRecord {
        @Attribute(.unique) var day: String
        var mood: String

        init(day: String, mood: String) {
            self.day = day
            self.mood = mood
        }
    }
}

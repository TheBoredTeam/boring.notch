import Foundation
import SakinaKit
import Testing

@MainActor
final class AdhkarReadingTests {
    private let folder = FileManager.default.temporaryDirectory
        .appending(path: "AdhkarReadingTests-\(UUID().uuidString)")
    private let zone = TimeZone(identifier: "Africa/Cairo")!
    private let scheduler = PrayerScheduler(
        location: PrayerLocation(
            latitude: 30.0444, longitude: 31.2357,
            timeZoneID: "Africa/Cairo", countryCode: "EG", displayName: "Cairo"
        ),
        settings: PrayerSettings(preset: .egypt)
    )
    private let store: WorshipStore
    private var reading = AdhkarReading()

    init() {
        store = WorshipStore(url: folder.appending(path: "Worship.store"))
    }

    deinit {
        try? FileManager.default.removeItem(at: folder)
    }

    private var clock: WorshipClock { WorshipClock(scheduler: scheduler, timeZone: zone) }

    private func time(_ prayer: SakinaPrayer, plus seconds: TimeInterval = 0) throws -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let noon = try #require(calendar.date(from: DateComponents(year: 2027, month: 1, day: 15, hour: 12)))
        return try #require(scheduler.times(onDayOf: noon).times[prayer]).addingTimeInterval(seconds)
    }

    private func place(_ set: AdhkarSetID, _ prayer: SakinaPrayer, plus seconds: TimeInterval = 0) throws -> AdhkarPlace {
        try clock.place(of: set, at: time(prayer, plus: seconds))
    }

    private func session(_ place: AdhkarPlace) -> AdhkarSession {
        reading.session(at: place, in: store)
    }

    private func count(_ step: String, at place: AdhkarPlace) -> Bool {
        reading.count(step, at: place, in: store)
    }

    private func fill(_ place: AdhkarPlace, except skipped: Set<String> = []) {
        var counts: [String: Int] = [:]
        for step in AdhkarLibrary.steps(in: place.set, after: place.prayer) where !skipped.contains(step.id) {
            counts[step.id] = step.count
        }
        store.setCounts(counts, in: place.set, after: place.prayer, on: place.day)
    }

    private func saveMine(_ dhikr: CustomDhikr..., on day: WorshipDay) {
        for dhikr in dhikr { store.saveCustomDhikr(dhikr, on: day) }
    }

    @Test func onlyTheAfterPrayerSetBelongsToAPrayer() throws {
        #expect(try place(.afterPrayer, .dhuhr).prayer == .dhuhr)
        #expect(try place(.afterPrayer, .asr, plus: -1).prayer == .dhuhr)
        #expect(try place(.afterPrayer, .asr) != place(.afterPrayer, .asr, plus: -1))
        #expect(try place(.morning, .asr) == place(.morning, .asr, plus: -1))
        #expect(try place(.morning, .fajr) != place(.morning, .fajr, plus: -1))
        #expect(try place(.afterPrayer, .fajr, plus: -1).prayer == .isha)
        let unlocated = WorshipClock(scheduler: nil, timeZone: zone)
        #expect(try unlocated.place(of: .afterPrayer, at: time(.asr)).prayer == nil)
    }

    @Test func eachCountIsSavedForItsPlace() throws {
        let morning = try place(.morning, .dhuhr)
        let step = "morning-3-ikhlas"
        fill(morning, except: [step])
        #expect(session(morning).current?.id == step)
        let filled = (1...3).map { _ in count(step, at: morning) }
        #expect(filled == [false, false, true])
        #expect(store.counts(in: .morning, after: nil, on: morning.day)[step] == 3)
        #expect(session(morning).current?.id == step)
        #expect(!count(step, at: morning))
        #expect(session(morning).counts[step] == 3)
    }

    @Test func aFullStepMovesOn() throws {
        let morning = try place(.morning, .dhuhr)
        #expect(count("morning-1-opening", at: morning))
        #expect(session(morning).index == 0)
        reading.moveOn(at: morning, in: store)
        #expect(session(morning).index == 1)
        reading.moveOn(at: morning, in: store)
        #expect(session(morning).index == 1)
    }

    @Test func aStepThatIsNotFullDoesNotMoveOn() throws {
        let morning = try place(.morning, .dhuhr)
        #expect(!count("morning-3-ikhlas", at: morning))
        reading.moveOn(at: morning, in: store)
        #expect(session(morning).current?.id == "morning-3-ikhlas")
    }

    @Test func leavingTheStepDuringThePauseCancelsTheMove() throws {
        let morning = try place(.morning, .dhuhr)
        reading.forward(at: morning, in: store)
        let filled = count("morning-2-kursi", at: morning)
        #expect(filled)
        reading.back(at: morning, in: store)
        reading.moveOn(at: morning, in: store)
        #expect(session(morning).index == 0)
        reading.forward(at: morning, in: store)
        reading.moveOn(at: morning, in: store)
        #expect(session(morning).index == 1)
    }

    @Test func aNewPrayerDuringThePauseCancelsTheMove() throws {
        let dhuhr = try place(.afterPrayer, .asr, plus: -1)
        let asr = try place(.afterPrayer, .asr)
        #expect(count("afterPrayer-1-salam", at: dhuhr))
        reading.moveOn(at: asr, in: store)
        #expect(session(asr).index == 0)
    }

    @Test func theLastStepMovesToTheFirstSkippedOne() throws {
        let morning = try place(.morning, .dhuhr)
        fill(morning, except: ["morning-5-bika", "morning-8-nimah", "morning-24-salawat"])
        while !session(morning).isLast { reading.forward(at: morning, in: store) }
        let filled = (1...10).map { _ in count("morning-24-salawat", at: morning) }
        #expect(filled.last == true)
        reading.moveOn(at: morning, in: store)
        #expect(session(morning).current?.id == "morning-5-bika")
        #expect(!reading.isFinished(at: morning, in: store))
    }

    @Test func aSetIsFinishedAfterThePause() throws {
        let morning = try place(.morning, .dhuhr)
        fill(morning, except: ["morning-22-ilm-nafi"])
        #expect(!reading.isFinished(at: morning, in: store))
        #expect(count("morning-22-ilm-nafi", at: morning))
        #expect(!reading.isFinished(at: morning, in: store))
        reading.moveOn(at: morning, in: store)
        #expect(reading.isFinished(at: morning, in: store))
        #expect(AdhkarReading().isFinished(at: morning, in: store))
    }

    @Test func aFinishedSetCanBeReadBackToItsEnd() throws {
        let morning = try place(.morning, .dhuhr)
        let last = "morning-24-salawat"
        fill(morning, except: [last])
        while !count(last, at: morning) {}
        reading.back(at: morning, in: store)
        #expect(!reading.isFinished(at: morning, in: store))
        #expect(session(morning).index == 24)
        reading.forward(at: morning, in: store)
        #expect(session(morning).current?.id == last)
        #expect(!reading.isFinished(at: morning, in: store))
        reading.forward(at: morning, in: store)
        #expect(reading.isFinished(at: morning, in: store))
    }

    @Test func forwardStopsAtTheLastStepOfAnUnfinishedSet() throws {
        let morning = try place(.morning, .dhuhr)
        for _ in 1...40 { reading.forward(at: morning, in: store) }
        #expect(session(morning).index == 25)
        #expect(!reading.isFinished(at: morning, in: store))
    }

    @Test func aClickAfterFajrCountsTheDrawnStepInTheNewDay() throws {
        let old = try place(.evening, .fajr, plus: -1)
        let new = try place(.evening, .fajr, plus: 1)
        fill(old, except: ["evening-9-afini"])
        #expect(!count("evening-9-afini", at: old))
        let before = store.counts(in: .evening, after: nil, on: old.day)
        #expect(!count("evening-9-afini", at: new))
        #expect(store.counts(in: .evening, after: nil, on: new.day) == ["evening-9-afini": 1])
        #expect(store.counts(in: .evening, after: nil, on: old.day) == before)
        #expect(session(new).current?.id == "evening-9-afini")
    }

    @Test func aClickAfterTheNextPrayerCountsForThatPrayer() throws {
        let dhuhr = try place(.afterPrayer, .asr, plus: -1)
        let asr = try place(.afterPrayer, .asr, plus: 1)
        #expect(!count("afterPrayer-4-hamd", at: dhuhr))
        #expect(!count("afterPrayer-4-hamd", at: asr))
        #expect(store.counts(in: .afterPrayer, after: .dhuhr, on: dhuhr.day) == ["afterPrayer-4-hamd": 1])
        #expect(store.counts(in: .afterPrayer, after: .asr, on: asr.day) == ["afterPrayer-4-hamd": 1])
    }

    @Test func aStepTheNextPrayerDoesNotHaveIsNotCounted() throws {
        let fajr = try place(.afterPrayer, .dhuhr, plus: -1)
        let dhuhr = try place(.afterPrayer, .dhuhr, plus: 1)
        fill(fajr, except: ["afterPrayer-8-ilm-nafi"])
        #expect(session(fajr).current?.id == "afterPrayer-8-ilm-nafi")
        #expect(!count("afterPrayer-8-ilm-nafi", at: dhuhr))
        #expect(store.counts(in: .afterPrayer, after: .dhuhr, on: dhuhr.day).isEmpty)
        #expect(session(dhuhr).index == 0)
    }

    @Test func theNextPrayerStartsTheSetAgain() throws {
        let dhuhr = try place(.afterPrayer, .asr, plus: -1)
        let asr = try place(.afterPrayer, .asr)
        fill(dhuhr)
        #expect(reading.isFinished(at: dhuhr, in: store))
        #expect(!reading.isFinished(at: asr, in: store))
        #expect(session(asr).index == 0)
        reading.forward(at: dhuhr, in: store)
        #expect(session(asr).index == 0)
    }

    @Test func startingAgainClearsOnlyThatPrayer() throws {
        let dhuhr = try place(.afterPrayer, .dhuhr)
        let asr = try place(.afterPrayer, .asr)
        let morning = try place(.morning, .asr)
        for place in [dhuhr, asr, morning] { fill(place) }
        reading.startAgain(at: asr, in: store)
        #expect(!reading.isFinished(at: asr, in: store))
        #expect(session(asr).index == 0)
        #expect(session(asr).counts.isEmpty)
        #expect(reading.isFinished(at: dhuhr, in: store))
        #expect(reading.isFinished(at: morning, in: store))
    }

    @Test func myAdhkarAreCountedWithoutASource() throws {
        let mine = try place(.mine, .dhuhr)
        #expect(session(mine).current == nil)
        #expect(!reading.isFinished(at: mine, in: store))
        let first = CustomDhikr(text: "حسبي الله", count: 1)
        let second = CustomDhikr(text: "سبحان الله", count: 2)
        saveMine(first, second, on: mine.day)
        #expect(session(mine).current == DhikrStep(id: first.id.uuidString, text: first.text, count: 1))
        #expect(count(first.id.uuidString, at: mine))
        reading.moveOn(at: mine, in: store)
        #expect(session(mine).current?.id == second.id.uuidString)
        #expect(store.counts(in: .mine, after: nil, on: mine.day) == [first.id.uuidString: 1])
    }

    @Test func removingTheShownDhikrShowsTheNextUnfinishedOne() throws {
        let mine = try place(.mine, .dhuhr)
        let first = CustomDhikr(text: "حسبي الله", count: 3)
        let second = CustomDhikr(text: "سبحان الله", count: 2)
        saveMine(first, second, on: mine.day)
        #expect(!count(second.id.uuidString, at: mine))
        store.removeCustomDhikr(second.id, from: mine.day)
        #expect(session(mine).current?.id == first.id.uuidString)
        #expect(!count(second.id.uuidString, at: mine))
        #expect(session(mine).counts.isEmpty)
    }
}

# Sakina Phase 2: Worship Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Let people mark prayers, sunnah and Quran pages, read adhkar with a count, use a tasbeeh and get a quiet dhikr reminder, all from the Prayer tab.

**Architecture:** Every rule, the bundled texts and the daily record live in `SakinaKit`, where `swift test` covers them. The app side is thin SwiftUI in `boringNotch/Sakina/Worship/`. One `WorshipClock` decides which day a mark belongs to, and every page asks it. One `WorshipStore` (SwiftData) holds the records.

**Tech Stack:** Swift 6, SwiftUI, SwiftData, Defaults, macOS 14+, Xcode 26.3, Swift Testing, Python 3 for the content script.

**Spec:** `docs/superpowers/specs/2026-12-24-sakina-phase2-worship-design.md`
**Mockup (approved):** `docs/superpowers/mockups/2026-12-24-phase2-worship.html`

## Global Constraints

- Start only after PR #1 is squash-merged: `git rebase --onto origin/main b9ce57c feature/phase2-worship`.
- The day runs from Fajr to Fajr. With no location it changes at midnight, and evening adhkar start at 15:00.
- No network request at runtime, no sync.
- Unmarked stays neutral: no red, no "missed", no percentage of prayers.
- Adhkar texts are Arabic in both app languages. Menus, sources and buttons have `en` and `ar` values in `boringNotch/Localizable.xcstrings`.
- Nothing is released before the user approves the content review page (Task 2).
- The notch never takes the keyboard. Counting is click-only.
- The reminder makes no sound, never touches music, and has no timer while it is off.
- Colors come from the existing `Color.prayer…` values. Arabic digits and times come from `PrayerTimeText`.
- Files in `boringNotch/Sakina` join the target by themselves: no project file edits for them.
- No explanatory comments. Commit subjects under 72 characters, a blank line, then a body with what and why.
- Package tests: `swift test --package-path Packages/SakinaKit`. App build: `xcodebuild -project boringNotch.xcodeproj -scheme boringNotch -configuration Debug -destination 'platform=macOS' -derivedDataPath build/dd CODE_SIGNING_ALLOWED=NO build`, expecting `** BUILD SUCCEEDED **`.
- UI tasks are checked by rendering the real view at 640 × 190 in Arabic and English and comparing it with the mockup. The rendering code is temporary and never committed.

## Review Focus

1. **00:30 after Isha.** A mark lands on the day that started at yesterday's Fajr. Pinned in Tasks 1 and 4.
2. **The page is open when Fajr comes.** It moves to the new, empty day by itself, and a click a second later marks the new day. Pinned in Tasks 1 and 5.
3. **The location or method changes during the day.** Marks already made stay visible, because records are keyed by date and never by time. Pinned in Task 4.
4. **The store cannot be opened.** The file is left untouched, the pages work for the session, and a line says that marks are not being saved. Pinned in Task 4.
5. **Fast clicking.** Clicks after a dhikr is full, during the pause before it moves on, never count toward the next one. Pinned in Task 3.

## Files

| File | Responsibility |
|---|---|
| `Packages/SakinaKit/Sources/SakinaKit/Worship/WorshipClock.swift` | Which day it is, open prayers, which adhkar set |
| `…/Worship/AdhkarLibrary.swift` | Loads and types the bundled texts |
| `…/Worship/AdhkarSession.swift`, `Tasbeeh.swift`, `QuranProgress.swift` | Counting rules |
| `…/Worship/WorshipStore.swift`, `WorshipSchema.swift` | Records on disk |
| `…/Worship/ReminderSchedule.swift` | When the next reminder is due |
| `…/Resources/adhkar.json`, `quran-pages.json` | Generated content |
| `tools/worship/build_content.py` | Builds both files and the review page |
| `boringNotch/Sakina/Worship/` | Rail, pages, reminder, settings |

---

### Task 1: The worship day

**Files:**
- Create: `Packages/SakinaKit/Sources/SakinaKit/Worship/WorshipClock.swift`
- Modify: `Packages/SakinaKit/Sources/SakinaKit/Prayer/PrayerScheduler.swift`
- Test: `Packages/SakinaKit/Tests/SakinaKitTests/WorshipClockTests.swift`

**Interfaces:**
- Consumes: `PrayerScheduler(location:settings:)`, `DayPrayerTimes`, `SakinaPrayer`.
- Produces:
```swift
public struct WorshipDay: Hashable, Comparable, Sendable {
    public let id: String                       // "2027-01-15"
}
public enum AdhkarSetID: String, CaseIterable, Codable, Sendable { case morning, evening, afterPrayer, mine }
public struct WorshipClock: Sendable {
    public init(scheduler: PrayerScheduler?, timeZone: TimeZone)
    public func day(at now: Date) -> WorshipDay
    public func times(at now: Date) -> DayPrayerTimes?       // nil without a scheduler
    public func openPrayers(at now: Date) -> Set<SakinaPrayer>
    public func latestPrayer(at now: Date) -> SakinaPrayer?
    public func openingSet(at now: Date) -> AdhkarSetID      // .morning or .evening
    public func nextChange(after now: Date) -> Date
}
// PrayerScheduler
public func times(onDayOf date: Date, addingDays offset: Int = 0) -> DayPrayerTimes
```

- [ ] **Step 1: Write the failing tests.** Cairo, preset `.egypt`, 15 January 2027 (Fajr 05:20, Asr 14:57, Isha 18:39):

```swift
@Test(arguments: [
    ("2027-01-15 00:30", "2027-01-14"), ("2027-01-15 05:19", "2027-01-14"),
    ("2027-01-15 05:20", "2027-01-15"), ("2027-01-15 23:59", "2027-01-15"),
])
func dayRunsFromFajrToFajr(now: String, day: String)            // clock.day(at:).id == day

@Test func ishaCanStillBeMarkedAfterMidnight()                  // openPrayers at 00:30 == all five
@Test func onlyPrayersWhoseTimeHasComeAreOpen()                 // at 13:00 == [.fajr, .dhuhr]
@Test func sunriseIsNeverOpen()
@Test func timesStayOnTheEndingDayUntilFajr()                   // times(at: 00:30)!.day.day == 14
@Test(arguments: [("05:20", .morning), ("14:56", .morning), ("14:57", .evening), ("00:30", .evening)])
func opensTheRightSet(time: String, set: AdhkarSetID)
@Test func withoutALocationTheDayChangesAtMidnight()            // 00:01 on the 15th is "2027-01-15"
@Test func withoutALocationEveningStartsAtThree()               // 14:59 morning, 15:00 evening, 02:00 evening
@Test func withoutFajrTheDayChangesAtMidnight()                 // 80° N in June, where times are empty
@Test func nextChangeIsTheNextPrayerFajrOrMidnight()            // at 13:00 it is 14:57
```
The clock times above come from the official table. Where the calculator is a minute away from it, take the boundary from `PrayerScheduler`, not from the table.
Without a location, 00:00–04:59 is evening and 05:00–14:59 is morning.

- [ ] **Step 2: Run them.** Expected: FAIL, `cannot find 'WorshipClock' in scope`.
- [ ] **Step 3: Implement.** `day(at:)` takes the calendar date in the location's time zone, and goes one day back when `now` is before that date's Fajr.
- [ ] **Step 4: Run all package tests.** Expected: PASS.
- [ ] **Step 5: Commit** "Add the Fajr-to-Fajr worship day".

### Task 2: Adhkar and Quran page content

**Files:**
- Create: `tools/worship/build_content.py`, `tools/worship/test_build_content.py`
- Create (generated): `Packages/SakinaKit/Sources/SakinaKit/Resources/adhkar.json`, `quran-pages.json`; `docs/content-review/2026-12-adhkar.html`
- Create: `Packages/SakinaKit/Sources/SakinaKit/Worship/AdhkarLibrary.swift`
- Create: `Packages/SakinaKit/Tests/SakinaKitTests/Fixtures/tanzil-passages.txt` (`surah|ayah|text`, copied unchanged from Tanzil Simple: 2:255, 112, 113, 114)
- Modify: `Packages/SakinaKit/Package.swift` (`resources: [.process("Resources")]` on the target), `THIRD_PARTY_LICENSES`
- Test: `Packages/SakinaKit/Tests/SakinaKitTests/AdhkarLibraryTests.swift`

**Interfaces:**
- Consumes: `AdhkarSetID` from Task 1.
- Produces:
```swift
public struct DhikrStep: Codable, Equatable, Identifiable, Sendable {
    public let id: String                // "morning-3-ikhlas", never reused
    public let text: String
    public let count: Int
    public let source: LocalizedPair?    // nil for My adhkar
    public let onlyAfter: [SakinaPrayer]?
}
public struct LocalizedPair: Codable, Equatable, Sendable { public let ar: String; public let en: String }
public enum AdhkarLibrary {
    public static func steps(in set: AdhkarSetID, after prayer: SakinaPrayer?) -> [DhikrStep]
    public static let reminderPhrases: [DhikrStep]
    public static let tasbeehPhrases: [String]
}
public struct QuranPages: Sendable {
    public static let count = 604
    public static func surah(onPage page: Int) -> (number: Int, name: LocalizedPair)
}
```

**Content decisions:**
- Inputs, checked by SHA-256 before use: `hisn.json` from `asellam/HisnElMuslim@872764c` (`b30a448e…9d80`), and `ar.json` from `Seen-Arabic/Morning-And-Evening-Adhkar-DB@39d422f` (`9e0dd6a1…c821`). The script takes local paths and downloads nothing.
- Tanzil inputs, also checked by SHA-256: Simple text 1.1 (`https://tanzil.net/pub/download/index.php?quranType=simple&outType=txt-2&agree=true`, `f3268cfe7a400add8a8024fe23368d66f58cc8baa51773fe94e323625c66344b`) and metadata 1.0 (`https://tanzil.net/res/text/metadata/quran-data.js`, `9e9930c592aaa34b5c7a79ff4e99ffdc782263a266090bfe2c49e4ed4bac4ca4`). Both headers say CC BY 3.0. The text must not be changed, its notice must be kept in the fixture and in `THIRD_PARTY_LICENSES`, and the app must name Tanzil with a link to tanzil.net.
- Tanzil's file puts the basmala in front of ayah 1 of each surah. The app shows it as it is there, inside the same step.
- Chapters: `أَذْكَارُ الصَّبَاحِ` (24), `أَذْكَارُ المَسَاءِ` (22), `الأَذْكَارُ بَعْدَ السَّلَامِ مِنَ الصَّلَاةِ` (8).
- Splits: morning 3 and evening 3 become al-Ikhlas ×3, al-Falaq ×3, an-Nas ×3. After prayer 1 becomes `أَسْتَغْفِرُ اللَّهَ` ×3, then `اللَّهُمَّ أَنْتَ السَّلَامُ…` ×1. After prayer 4 becomes ×33, ×33, ×33, then ×1. After prayer 5 becomes the three surahs ×1. Totals after splitting: morning 26, evening 24, after prayer 14.
- After prayer 7 (×10) is shown only after Fajr and Maghrib, and after prayer 8 only after Fajr, as the book says in brackets. The brackets leave the text and become `onlyAfter`.
- After prayer 4 in the source reads `سُبْحَانَ اللَّهُ`. The correct ending is `اللَّهِ`. The review page lists this as a correction.
- `source` holds only the hadith reference. The virtue text ("من قالها…") goes on the review page and stays out of the app.
- English sources are the collection names in transliteration, from one table in the script. An unknown name stops the build.
- Tasbeeh phrases: `سبحان الله`, `الحمد لله`, `الله أكبر`, `أستغفر الله`. Reminder phrases come from the reviewed steps with at most 60 letters.
- `quran-pages.json` is built from Tanzil's `quran-data.js` (CC BY 3.0): the surah of the first ayah on each page, and the surah names.
- The review page shows, for each step: text, count, source, set, whether it was split or corrected, and every letter that differs from the second copy.

- [ ] **Step 1: Write the failing Python tests:** a wrong hash stops the build; the three splits give the texts and counts above; an unknown source name stops the build; two runs give identical files.
- [ ] **Step 2: Write the script, run its tests** with `python3 -m unittest discover -s tools/worship`. Expected: OK. Generate the files.
- [ ] **Step 3: Write the failing Swift tests:**

```swift
@Test(arguments: [(AdhkarSetID.morning, 26), (.evening, 24)])
func setsAreComplete(set: AdhkarSetID, steps: Int)
@Test(arguments: [(SakinaPrayer.fajr, 14), (.maghrib, 13), (.dhuhr, 12)])
func afterPrayerDependsOnThePrayer(prayer: SakinaPrayer, steps: Int)
@Test func everyStepHasACountASourceAndAUniqueID()
@Test func quranPassagesMatchTanzilLetterByLetter()     // against Fixtures/tanzil-passages.txt
@Test func noTextKeepsEditorialBrackets()               // no "(", "{", "[" or "*"
@Test(arguments: [(1, 1), (2, 2), (50, 3), (253, 13), (604, 112)])
func surahOfAPage(page: Int, surah: Int)
```
- [ ] **Step 4: Implement `AdhkarLibrary` and `QuranPages`, run all package tests.** Expected: PASS.
- [ ] **Step 5: Add the four credits** (HisnElMuslim, Seen-Arabic, Tanzil text with its link, Tanzil metadata) to `THIRD_PARTY_LICENSES`. About already opens that file.
- [ ] **Step 6: Commit** "Add the adhkar texts with their sources".
- [ ] **Step 7: Show the review page to the user.** Tasks 3 to 10 may go on while they read it. Release may not.

### Task 3: Counting rules

**Files:**
- Create: `Packages/SakinaKit/Sources/SakinaKit/Worship/AdhkarSession.swift`, `Tasbeeh.swift`, `QuranProgress.swift`
- Test: `AdhkarSessionTests.swift`, `TasbeehTests.swift`, `QuranProgressTests.swift`

**Interfaces:**
- Consumes: `DhikrStep`.
- Produces:
```swift
public struct AdhkarSession: Equatable, Sendable {
    public init(steps: [DhikrStep], counts: [String: Int])
    public private(set) var index: Int
    public private(set) var counts: [String: Int]
    public var current: DhikrStep? { get }
    public var isCurrentFull: Bool { get }
    public var isComplete: Bool { get }
    public mutating func tap() -> Bool        // true only on the tap that fills the step
    public mutating func forward()
    public mutating func back()
}
public enum TasbeehTarget: Int, CaseIterable, Codable, Sendable { case thirtyThree = 33, hundred = 100, none = 0 }
public struct Tasbeeh: Codable, Equatable, Sendable {
    public var target: TasbeehTarget
    public private(set) var count: Int
    public private(set) var total: Int
    public mutating func tap()
    public mutating func reset()
}
public struct QuranProgress: Equatable, Sendable {
    public private(set) var pagesToday: Int
    public private(set) var currentPage: Int
    public mutating func add()
    public mutating func undo()
}
```

- [ ] **Step 1: Write the failing tests:**

```swift
@Test func opensOnTheFirstUnfinishedStep()
@Test func tapFillsTheStepOnce()                    // ×3: false, false, true
@Test func tapsOnAFullStepDoNothing()               // Review Focus 5
@Test func forwardStopsAtTheEndAndBackAtTheStart()
@Test func countsForRemovedStepsAreIgnored()
@Test func aLoweredCountMakesTheStepFull()          // 5 done, the custom dhikr now asks for 3
@Test func anEmptySetHasNoCurrentStep()
@Test func ringStartsAgainAfterTheTarget()          // 33 taps: count 33; 34th: count 1, total 34
@Test func withoutATargetTheRingKeepsCounting()
@Test func resetKeepsTheTotal()
@Test func pageAfter604IsPageOne()
@Test func undoGoesBackOnePageAndStopsAtZero()      // from page 1 to 604; at 0 nothing changes
```
- [ ] **Step 2: Run them.** Expected: FAIL. **Step 3: Implement. Step 4: Run.** Expected: PASS.
- [ ] **Step 5: Commit** "Add the counting rules for adhkar and Quran pages".

### Task 4: Daily records

**Files:**
- Create: `Packages/SakinaKit/Sources/SakinaKit/Worship/WorshipSchema.swift`, `WorshipStore.swift`
- Test: `Packages/SakinaKit/Tests/SakinaKitTests/WorshipStoreTests.swift`

**Interfaces:**
- Consumes: `WorshipDay`, `AdhkarSetID`, `Tasbeeh`.
- Produces:
```swift
public enum SunnahPrayer: String, CaseIterable, Codable, Sendable {
    case beforeFajr, beforeDhuhr, afterDhuhr, afterMaghrib, afterIsha, duha, witr
    public var rakaat: Int? { get }             // 2, 4, 2, 2, 2, nil, nil
}
public struct ExtraWorship: Identifiable, Equatable, Sendable { public let id: UUID; public var name: String }
public struct CustomDhikr: Identifiable, Equatable, Sendable { public let id: UUID; public var text: String; public var count: Int }
public struct DaySummary: Equatable, Sendable {
    public var prayers: Set<SakinaPrayer>
    public var sunnah: Set<SunnahPrayer>
    public var extras: Set<UUID>
    public var quranPages: Int
    public var tasbeeh: Tasbeeh
}
@MainActor @Observable public final class WorshipStore {
    public init(url: URL)
    public let isSaving: Bool                   // false when the file could not be opened
    public func summary(of day: WorshipDay) -> DaySummary
    public func toggle(_ prayer: SakinaPrayer, on day: WorshipDay)
    public func toggle(_ sunnah: SunnahPrayer, on day: WorshipDay)
    public func toggle(extra id: UUID, on day: WorshipDay)
    public func setQuranPages(_ pages: Int, on day: WorshipDay)
    public func setTasbeeh(_ tasbeeh: Tasbeeh, on day: WorshipDay)
    public func counts(in set: AdhkarSetID, after prayer: SakinaPrayer?, on day: WorshipDay) -> [String: Int]
    public func setCounts(_ counts: [String: Int], in set: AdhkarSetID, after prayer: SakinaPrayer?, on day: WorshipDay)
    public func extras(on day: WorshipDay) -> [ExtraWorship]
    public func addExtra(name: String, on day: WorshipDay)
    public func renameExtra(_ id: UUID, to name: String)
    public func removeExtra(_ id: UUID, from day: WorshipDay)
    public func customAdhkar(on day: WorshipDay) -> [CustomDhikr]
    public func saveCustomDhikr(_ dhikr: CustomDhikr, on day: WorshipDay)
    public func removeCustomDhikr(_ id: UUID, from day: WorshipDay)
    public func moveCustomAdhkar(fromOffsets: IndexSet, toOffset: Int)
}
```

**Decisions:** three models (`DayRecord` with a unique `day` string, `ExtraWorshipRecord`, `CustomDhikrRecord`) inside `enum WorshipSchemaV1: VersionedSchema`, so phase 4 can migrate. Extras and custom adhkar have an `addedOn` and an optional `hiddenFrom` day. Adhkar counts are stored as JSON data keyed by set, and `afterPrayer` also by prayer. Every change saves at once. If the container fails to open, the store uses an in-memory one, sets `isSaving` to false, and does not move, rename or delete the file.

- [ ] **Step 1: Write the failing tests** (each uses its own temporary file):

```swift
@Test func marksSurviveReopening()
@Test func togglingTwiceClearsTheMark()
@Test func aMarkAtHalfPastMidnightBelongsToYesterday()       // with WorshipClock, Review Focus 1
@Test func marksStayWhenTheLocationChanges()                 // Cairo, then Makkah, same date
@Test func removingAnExtraKeepsPastDays()                    // visible yesterday, gone today
@Test func afterPrayerCountsStartAgainAtTheNextPrayer()      // Dhuhr counts are not shown for Asr
@Test func customAdhkarKeepTheirOrder()
@Test func aBrokenFileIsLeftUntouched()                      // same bytes after opening, isSaving == false
@Test func blankNamesAndTextsAreNotSaved()                   // "", "  "
```
- [ ] **Step 2: Run them.** Expected: FAIL. **Step 3: Implement. Step 4: Run.** Expected: PASS.
- [ ] **Step 5: Commit** "Store the daily worship record on disk".

### Task 5: The rail and the Times page

**Files:**
- Create: `boringNotch/Sakina/Worship/WorshipServices.swift`, `WorshipTabView.swift`, `WorshipPage.swift`
- Modify: `boringNotch/Sakina/Prayer/PrayerTabView.swift`, `PrayerViewModel.swift`, `boringNotch/Sakina/Settings/SakinaDefaults.swift`, `boringNotch/ContentView.swift` (the `.prayer` case shows `WorshipTabView()`), `boringNotch/Localizable.xcstrings`

**Interfaces:**
- Consumes: `WorshipClock`, `WorshipStore`, `PrayerConfiguration.current`.
- Produces:
```swift
enum WorshipPage: String, CaseIterable, Defaults.Serializable { case times, day, adhkar, tasbeeh }
@MainActor @Observable final class WorshipServices {
    static let shared: WorshipServices
    let store: WorshipStore                        // Application Support/Sakina/Worship.store
    private(set) var now: Date                     // moves at every WorshipClock.nextChange, wake and location change
    var clock: WorshipClock { get }
    var today: WorshipDay { get }
}
extension Defaults.Keys { static let worshipPage: Key<WorshipPage> }   // "worshipPage", default .times
```

- [ ] **Step 1: Build the rail:** four 32 × 30 buttons (`clock`, `checklist`, `book`, `circle.hexagongrid`), each with an accessibility label and a tooltip. The selected page is saved.
- [ ] **Step 2: Move the Times page to the worship day.** `PrayerViewModel` takes its rows from `clock.times(at:)`; "next prayer" and the countdown do not change. Rows in `openPrayers` get a check button with the accessibility value "Marked" / "Not marked" ("عليها علامة" / "بدون علامة").
- [ ] **Step 3: Handle Fajr with the page open.** `WorshipServices` sleeps until `nextChange`, and checks again on wake, on `NSSystemClockDidChange` and when `PrayerLocationProvider.revision` changes.
- [ ] **Step 4: Build, then render** the page in ar and en at 13:00 and at 00:30, and with no location. Expected: matches section 1 of the mockup; at 00:30 it shows yesterday's row with Isha markable; with no location the city message sits beside a working rail.
- [ ] **Step 5: Commit** "Add the worship pages rail and prayer marks".

### Task 6: My day

**Files:**
- Create: `boringNotch/Sakina/Worship/MyDayView.swift`
- Modify: `SakinaDefaults.swift`, `Localizable.xcstrings`

**Interfaces:**
- Consumes: `WorshipServices`, `WorshipStore`, `QuranProgress`, `QuranPages`.
- Produces: `Defaults.Keys.showsSunnah` (Bool, true), `quranDailyPages` (Int, 4), `quranCurrentPage` (Int, 1).

- [ ] **Step 1: Build the chips:** the seven sunnah items when `showsSunnah` is on, then extras. They wrap, and scroll after two rows. Header: "Fard prayers 2 of 5" / "الفروض ٢ من ٥".
- [ ] **Step 2: Build the Quran row:** progress up to the target, "3 of 4 pages", the page and surah, − and +. − is disabled at 0. Past the target the bar stays full and the count goes on.
- [ ] **Step 3: Show "Marks aren't being saved right now." / "العلامات لا تُحفظ الآن."** in place of the header count when `store.isSaving` is false.
- [ ] **Step 4: Build and render** ar and en: normal, twelve extras with a 40-letter name, and nothing marked. Expected: matches section 2, nothing cut off or overlapping.
- [ ] **Step 5: Commit** "Add the My day page".

### Task 7: Adhkar page

**Files:**
- Create: `boringNotch/Sakina/Worship/AdhkarView.swift`, `AdhkarViewModel.swift`, `CountRing.swift`
- Modify: `Localizable.xcstrings`

**Interfaces:**
- Consumes: `AdhkarLibrary`, `AdhkarSession`, `WorshipClock.openingSet`, `latestPrayer`, the store's counts.
- Produces: `struct CountRing: View { init(fraction: Double, value: String, caption: String?) }`

- [ ] **Step 1: Build the page.** A set menu, "14 of 26", the text at 19 pt (15 pt above 180 letters) in a vertical scroll view, the source below it, back and forward buttons, the ring. Clicking the text or the ring counts; dragging scrolls. The text is right to left in both languages.
- [ ] **Step 2: Move on after a full count:** 0.6 s after `tap()` returns true, and only if the step has not changed in between.
- [ ] **Step 3: Choose the set.** It opens on `openingSet`. A set chosen by hand stays until the notch closes. My adhkar, when empty, shows "Add your adhkar in Settings" with a button. A finished set shows "Done for today" / "اكتملت اليوم" and a "Start again" button.
- [ ] **Step 4: Build and render** ar and en: Ayat al-Kursi (longest text), a ×100 step, a finished set, an empty My adhkar. Expected: matches section 3, and vowel marks are not clipped.
- [ ] **Step 5: Commit** "Add the adhkar page".

### Task 8: Tasbeeh page

**Files:**
- Create: `boringNotch/Sakina/Worship/TasbeehView.swift`
- Modify: `SakinaDefaults.swift` (`tasbeehPhrase`: String, the first phrase; `tasbeehTarget`: `TasbeehTarget`, `.thirtyThree`), `Localizable.xcstrings`

- [ ] **Step 1: Build the page:** phrase at 26 pt, four phrase chips, a 33 / 100 / None menu, reset, "132 today" / "اليوم ١٣٢" (the mockup says "النهارده"; the rest of the app uses formal Arabic), `CountRing`. The whole phrase area and the ring count. Changing the phrase or target clears the ring and keeps the total.
- [ ] **Step 2: Build and render** ar and en at 21 of 33, 33 of 33, and no target with 1,234. Expected: matches section 4.
- [ ] **Step 3: Commit** "Add the tasbeeh page".

### Task 9: Dhikr reminder

**Files:**
- Create: `Packages/SakinaKit/Sources/SakinaKit/Worship/ReminderSchedule.swift`, `boringNotch/Sakina/Worship/DhikrReminder.swift`, `DhikrReminderView.swift`
- Modify: `boringNotch/ContentView.swift` (a row below the closed notch), `boringNotch/observers/FullscreenMediaDetection.swift`, `boringNotch/Sakina/Prayer/PrayerConfiguration.swift` (`PrayerServices.start()`), `SakinaDefaults.swift`
- Test: `Packages/SakinaKit/Tests/SakinaKitTests/ReminderScheduleTests.swift`

**Interfaces:**
- Produces:
```swift
public struct ReminderSchedule: Codable, Equatable, Sendable {
    public var isOn: Bool            // false
    public var minutes: Int          // 15, 30, 60 or 120; default 30
    public var startHour: Int        // 9
    public var endHour: Int          // 23
    public func next(after now: Date, in calendar: Calendar) -> Date?     // nil when off
}
@MainActor @Observable final class DhikrReminder {
    static let shared: DhikrReminder
    private(set) var current: DhikrStep?
    func start()
}
```
- `FullscreenMediaDetector` gains `@Published private(set) var fullscreenScreens: Set<String>`, not filtered by the now-playing option.

- [ ] **Step 1: Write the failing tests:**

```swift
@Test func offMeansNoDate()
@Test func firesOnTheIntervalFromTheStartHour()        // 9–23 every 30: 10:10 gives 10:30
@Test func theEndHourItselfIsIncluded()                // 22:45 gives 23:00, 23:00 gives 09:00 tomorrow
@Test func hoursMayCrossMidnight()                     // 20–2 every 60: 23:30 gives 00:00, 02:00 gives 20:00
@Test func equalHoursMeanAllDay()
@Test func staysOnTheHourWhenTheClocksChange()         // Africa/Cairo, 30 April 2027
```
- [ ] **Step 2: Run (FAIL), implement, run (PASS).**
- [ ] **Step 3: Build the controller.** One timer, only while `isOn`. When it fires it shows a phrase for 8 s, never the same one twice in a row. It shows nothing if an adhan alert is up, the screen is locked (`com.apple.screenIsLocked` / `com.apple.screenIsUnlocked`) or the Mac just woke up from a passed slot. A new adhan alert clears it at once.
- [ ] **Step 4: Build the row.** Each notch decides once, when `current` changes: it shows the row only if it is closed, has no sneak peek and its screen is not in `fullscreenScreens`. Opening the notch hides it for good. The row must not take part in the `sneakPeek.show` checks that stop hover from opening the notch.
- [ ] **Step 5: Check in the running app** with a DEBUG argument `--test-dhikr`: it appears below the camera for 8 s, music keeps playing, hover still opens the notch, and `--test-adhan` during it replaces it. With the reminder off, a debugger breakpoint in the timer setup is never hit.
- [ ] **Step 6: Commit** "Add the quiet dhikr reminder".

### Task 10: Settings → Worship

**Files:**
- Create: `boringNotch/Sakina/Worship/WorshipSettingsView.swift`
- Modify: `boringNotch/components/Settings/SettingsView.swift` (a "Worship" entry after "Prayer"), `boringNotch/Sakina/Settings/SettingsNavigation.swift` (`showWorshipSettings()`), `Localizable.xcstrings`

- [ ] **Step 1: Build the sections in the mockup's order.** Reminder: switch, interval, from and to hours in the user's clock format. My day: pages a day (stepper 1–60), current page (1–604, with the surah name beside it), sunnah switch, extra worship with add, rename and remove. Adhkar: My adhkar with text, a count of 1–1000, reorder and remove.
- [ ] **Step 2: Reject bad input quietly:** Save is disabled while a name or text is blank; numbers outside the range go to the nearest allowed value.
- [ ] **Step 3: Build and render** ar and en, empty and with ten entries. Expected: matches section 6.
- [ ] **Step 4: Commit** "Add the worship settings".

### Task 11: Whole-feature check

- [ ] **Step 1:** Run the package tests, the Python tests and a Release build.
- [ ] **Step 2:** In the running app: mark things, quit, reopen, and confirm they are still there. Then copy a newer build over the app, open it, and confirm again.
- [ ] **Step 3:** Launch once with a DEBUG argument `--now "2027-01-15 00:30"` that feeds `WorshipServices.now`: a mark must land on 14 January. With `05:21` the page must be empty.
- [ ] **Step 4:** Search the diff for `URLSession` and `http`. Expected: only links in credits.
- [ ] **Step 5:** Update the README (Worship section, sources, and a known limit: Maghrib can be a minute early in Dubai and Al Ain) and the roadmap. Commit "Describe the worship pages in the README".
- [ ] **Step 6:** Open the PR against `main`. Its description says whether the content review page is approved.

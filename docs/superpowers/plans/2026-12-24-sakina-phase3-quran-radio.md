# Sakina Phase 3: Quran Radio, Verses and Lyrics Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Play Quran radio and single surahs from the notch, with the verse being recited on screen when its position is known, and lyrics that follow songs.

**Architecture:** Every rule, the Quran text, the timings and the station list live in `SakinaKit`, tested with `swift test`. One app-side player implements `MediaControllerProtocol`, and `MusicManager` puts it in front of the user's own controller while Sakina's audio holds the slot. Home, the closed notch and the adhan keep reading `MusicManager`.

**Tech Stack:** Swift 6, SwiftUI, AVFoundation, MediaPlayer, Defaults, macOS 14+, Swift Testing, Python 3 for the content tool.

**Spec:** `docs/superpowers/specs/2026-12-24-sakina-phase3-quran-radio-design.md`
**Mockup (approved):** `docs/superpowers/mockups/2026-12-24-phase3-quran-radio.html`

## Global Constraints

- **No code before the coordinator says that phase 4a is merged.** Then rebase this unpushed branch on `origin/main`, and re-read `ContentView.swift`, `MusicManager.swift` and `boringNotch/Sakina/Notch/`: the line numbers and names below are from before 4a.
- Quran text on screen comes only from the bundled Tanzil file, whose bytes are never changed. SHA-256 `f3268cfe7a400add8a8024fe23368d66f58cc8baa51773fe94e323625c66344b`.
- Never type or correct Quran text, in tests and mock data too: read it from the file.
- Radio adds no request to the notch arbiter and no branch to `ContentView`.
- National stations that play: Cairo, Jordan, Algeria, Sharjah, Qatar. Saudi Arabia and Kuwait open their official page.
- Length limits: verses 1 second, lyrics 2 seconds.
- LRCLIB User-Agent: `Sakina v<version> (https://github.com/obadasemary/sakina)`. No other request carries the app's or the user's details.
- `enableLyrics` stays off by default. Nothing starts playing at launch or on wake.
- Texts have `en` and `ar` values in `boringNotch/Localizable.xcstrings`, which Tasks 7 to 10 all modify. In Arabic, no middle dot beside a digit. Digits and times come from `PrayerTimeText`, colors from `Color.prayer…`, Quran text uses `Font.dhikr`.
- Files in `boringNotch/Sakina` join the target by themselves.
- No explanatory comments. Commit subjects under 72 characters, a blank line, then a body with what and why.
- Nobody plays sound during development. Players are tested with a fake engine; streams are checked by loading, never playing.
- Package tests: `swift test --package-path Packages/SakinaKit`. App build: `xcodebuild -project boringNotch.xcodeproj -scheme boringNotch -configuration Debug -destination 'platform=macOS' -derivedDataPath build/dd CODE_SIGNING_ALLOWED=NO build`, expecting `** BUILD SUCCEEDED **`. 20 GiB free first, and one build at a time on this Mac. A build that will be run, the trial's included, is ad-hoc signed with `CODE_SIGN_IDENTITY=- ENABLE_HARDENED_RUNTIME=NO` instead of `CODE_SIGNING_ALLOWED=NO`.
- Animations go through 4a's `NotchMotion`, so Reduce Motion is honored.
- UI tasks are checked by rendering the real view off screen at 640 × 190, in Arabic and English, against the mockup. Start from the phase 2 harness (`/Users/obada/Developer/Sakina/.superpowers/sdd/2026-12-24-sakina-phase2-worship/pr-harness`) and change its paths. Harness code is never committed.

## Review Focus

1. **The user starts another station while the first is still connecting.** Only the last one plays; a late answer from the first changes nothing. Pinned in Task 6.
2. **Seeking or pausing in Spotify in the middle of a verse.** The verse is right within half a second, and stays still while paused. Pinned in Tasks 3 and 9.
3. **Skipping quickly through songs.** Words of an earlier song never appear under a later one. Pinned in Task 9.
4. **The network goes away in the middle of a surah.** The page says so, and play continues from the same place. Pinned in Task 6.
5. **The adhan comes while a station is retrying.** No radio is heard until it ends. Pinned in Task 6.

## Files

| File | Responsibility |
|---|---|
| `tools/quran/build_content.py`, `reciters.json`, `stations.json` | Builds the bundled data and the review page |
| `Packages/SakinaKit/Sources/SakinaKit/Resources/` | `quran-simple.txt`, `stations.json`, `recitations.json`, one `timing-<code>.json` per reciter |
| `Packages/SakinaKit/Sources/SakinaKit/Quran/QuranText.swift`, `QuranTextGuard.swift` | Verses, the basmalah split, spotting Quran in lyrics |
| `…/Quran/Recitations.swift`, `QuranStations.swift` | Typed access to the bundled data |
| `…/Quran/VerseTimeline.swift` | Which verse, and when the next one starts |
| `…/Quran/RecitationMatcher.swift` | Is this track a recitation, and which one |
| `…/Quran/SyncedLyrics.swift` | LRC, choosing a result, waiting after a 429 |
| `…/Quran/QuranSession.swift`, `PlaybackHandover.swift` | Player rules and who has the slot |
| `boringNotch/Sakina/Quran/` | Engine, player, page, verse view, track text, settings |

---

### Task 1: Quran text

**Files:**
- Create: `Quran/QuranText.swift`, `Quran/QuranTextGuard.swift`, `Resources/quran-simple.txt` (copy of `/Users/obada/Developer/Sakina/.superpowers/sdd/2026-12-24-sakina-phase2-worship/inputs/tanzil/quran-simple.txt`)
- Test: `QuranTextTests.swift`, `QuranTextGuardTests.swift`

**Interfaces:**
- Consumes: `SearchFolding.fold`, `QuranPages` surah names.
- Produces:
```swift
public struct QuranText: Sendable {
    public static let bundled: QuranText                    // parsed once, on first use
    public func verseCount(of surah: Int) -> Int
    public func verse(_ number: Int, of surah: Int) -> String      // as in the file
    public func basmalah(of surah: Int) -> String?                 // nil for 1 and 9
    public func verseWithoutBasmalah(_ number: Int, of surah: Int) -> String
}
public struct QuranTextGuard: Sendable {
    public init(text: QuranText)
    public func containsQuran(_ lines: [String]) -> Bool
}
```

- [ ] **Step 1: Write the failing tests:**

```swift
@Test func bundledFileIsTanzilsFile()                 // SHA-256 of the resource
@Test func has6236Verses()                            // and 114 surahs, counts equal to the file's last verse numbers
@Test func basmalahAndRestMakeTheWholeVerse()         // for all 112: basmalah + " " + rest == verse(1)
@Test func fatihaAndTawbaHaveNoSeparateBasmalah()
@Test func surahs95And97SplitToo()                    // rest does not start with the basmalah's words
@Test func findsAVerseWithoutMarks()                  // 67:2 from the file, folded
@Test func findsPartOfAVerse()                        // its words 3 to 7
@Test func findsUthmaniSpelling()                     // 1:2 with its alefs removed, built from the file
@Test func ignoresThreeWords()                        // words 3 to 5 of 67:2
@Test func ordinaryLinesAreNotQuran()                 // "هذا سطر عادي من أغنية جديدة", "a line of an English song"
```
- [ ] **Step 2: Run them.** Expected: FAIL.
- [ ] **Step 3: Implement.** The basmalah is the first four words of verse 1. The guard compares letters only: fold, drop alefs and hamzas, then look for each line of four or more words inside the joined words of a surah, at word borders.
- [ ] **Step 4: Run all package tests.** Expected: PASS.
- [ ] **Step 5: Commit** "Add the whole Quran text from Tanzil".

### Task 2: Reciters, timings and stations

**Files:**
- Create: `tools/quran/build_content.py`, `test_build_content.py`, `reciters.json`, `stations.json`
- Create (generated): `Resources/recitations.json`, `Resources/stations.json`, `Resources/timing-*.json`, `docs/content-review/2026-12-quran.html`
- Create: `Quran/Recitations.swift`, `Quran/QuranStations.swift`
- Modify: `THIRD_PARTY_LICENSES`, `README.md` credits, `.github/workflows` (the line that runs `tools/worship` tests also runs `tools/quran`)
- Test: `RecitationsTests.swift`, `QuranStationsTests.swift`

**Interfaces:**
- Produces:
```swift
public struct Reciter: Identifiable, Equatable, Sendable {
    public let id: String                  // "mahmoud-husary/r1"
    public let name: LocalizedPair
    public let aliases: [String]
    public func audioURL(surah: Int) -> URL
    public func length(ofSurah surah: Int) -> TimeInterval
    public func hasVerses(inSurah surah: Int) -> Bool
}
public struct TimedVerse: Equatable, Sendable { public let verse: Int; public let start, end: TimeInterval }
public enum Recitations {
    public static let reciters: [Reciter]
    public static func timing(reciter: Reciter.ID, surah: Int) -> [TimedVerse]?   // nil without verses
}
public struct QuranStation: Identifiable, Equatable, Sendable {
    public enum Source: Equatable, Sendable { case stream(URL), page(URL) }
    public let id: String                  // "cairo", "reciter-mahmoud-husary"
    public let name, detail: LocalizedPair
    public let source: Source
}
public enum QuranStations { public static let all: [QuranStation] }   // national first, then reciters
```

**Content decisions:**
- Timings: `https://cdn.mp3quran.net/timings/2026.12.97/recitations/<id>.json`, the `ayah_timings` and `duration_ms` of each surah. The tool reads files from a folder and stops if a file's SHA-256 is not the one kept in `reciters.json`. The folder (about 60 MB) is `inputs/quran/` in this plan's ledger under `/Users/obada/Developer/Sakina/.superpowers/sdd/`, never committed. A separate `--download` step fills it and prints the hashes. Audio addresses, names (`?locale=ar`, `?locale=en`) and reciter stations (`/v4/radios?all=true`, category `reciters`) come from saved API answers in the same folder.
- Reciters, all with 114 surahs in this release and a station: `mahmoud-husary/r1`, `mishary-alafasy/r1`, `muhammad-minshawi/r1`, `abdulbasit-abdulsamad/r3`, `maher-muaiqly/r1`, `saad-ghamdi/r1`, `abdulrahman-sudais/r1`, `saud-shuraim/r1`, `mahmoud-banna/r1`, `mustafa-ismail/r1`, `muhammad-ayyub/r1`, `ali-hudhaifi/r1`, `yasser-dosari/r1`, `nasser-qatami/r1`, `ahmad-ajmi/r1`, `fares-abbad/r1`, `abubakr-shatri/r1`, `hani-rifai/r1`, `muhammad-jibreel/r1`, `muhammad-tablawi/r1`, `idrees-abkar/r1`, `khalid-jalil/r1`, `bandar-baleela/r1`, `abdullah-juhani/r1`, `ali-jaber/r1`.
- A surah has verses only if: numbers above 0 start at 1, end at the surah's verse count, and each next one is the same or one higher; every end is after its start; no entry starts before the one before it ends; the last end is at most 1 second after the length. Entries 0 (basmalah) and -1 (isti'adha) are kept. Al-Mulk by al-Ajmi must fail, al-Kahf by Hani ar-Rifai (verse 94 twice) must pass.
- National stations, in this order, with the addresses in the spec's table over `https`: Cairo, Jordan, Algeria, Sharjah, Qatar, then Saudi Arabia (`https://radioplus.sba.sa`) and Kuwait (`https://51.com.kw/radio-live/371/القران-الكريم`) as pages; both were opened during research. Every detail text is "إذاعة القرآن الكريم" / "Quran radio"; reciters have "تلاوة متواصلة" / "Continuous recitation".
- The review page lists: Tanzil edition, hash and the verse count of each surah; the basmalah rule with 95 and 97 shown; every reciter with the surahs that play without verses; every station with address, source of the address, terms found, and a box "I heard it and it is this station". Cairo and Jordan carry the note that their address is on no page of the broadcaster.

- [ ] **Step 1: Write the failing Python tests:** a wrong hash stops the build; the rule above on six small made-up timings (good, repeated verse, missing verse, jump back, overlap, too long); a Warsh recitation stops the build; two runs give identical files.
- [ ] **Step 2: Write the tool, run** `python3 -m unittest discover -s tools/quran`. Expected: OK. Generate the files.
- [ ] **Step 3: Write the failing Swift tests:**

```swift
@Test func has25RecitersWithAllSurahs()               // length > 0 for all 114
@Test func timingsFollowTheText()                     // last verse == QuranText.bundled.verseCount, for every surah with verses
@Test func ajmisMulkHasNoVerses()
@Test func rifaisKahfRepeatsVerse94()
@Test func stationsPlayOrOpenAsDecided()              // five national streams, two pages, 25 reciters
@Test func everyAddressIsHTTPS()
```
- [ ] **Step 4: Implement the loaders.** A reciter's timing file is read on first use, not at launch. **Run all package tests.** Expected: PASS.
- [ ] **Step 5: Load every stream and one surah of each reciter** with `AVURLAsset.load(.isPlayable)` in a scratch program that never plays, with arbitrary loads allowed as in the app. List failures in the report. A reciter station that fails is left out; a national one goes to the user.
- [ ] **Step 6: Credits, then commit** "Add Quran reciters, verse times and stations". Show the user the review page; later tasks go on meanwhile, a release does not.

### Task 3: Which verse is being recited

**Files:** Create `Quran/VerseTimeline.swift`. Test: `VerseTimelineTests.swift`.

**Interfaces:**
- Consumes: `TimedVerse`, `Recitations.timing`, `QuranText`.
- Produces:
```swift
public struct VerseTimeline: Equatable, Sendable {
    public enum Line: Equatable, Sendable { case surahName, basmalah, verse(Int) }
    public init?(reciter: Reciter.ID, surah: Int, audioLength: TimeInterval)   // nil without verses or over 1 s apart
    public init(entries: [TimedVerse])
    public func line(at time: TimeInterval) -> Line
    public func progress(at time: TimeInterval) -> Double          // 0...1 in the current entry, for scrolling
    public func nextChange(after time: TimeInterval) -> TimeInterval?
    public func startOfPreviousVerse(at time: TimeInterval) -> TimeInterval
    public func startOfNextVerse(at time: TimeInterval) -> TimeInterval?
    public func text(of line: Line, surah: Int, in text: QuranText) -> String?   // nil for the surah's name
}
```

- [ ] **Step 1: Write the failing tests,** with al-Husary's al-Mulk (basmalah 0.297–6.910, verse 1 8.850–21.505, verse 2 23.880–43.900):

```swift
@Test(arguments: [(0.0, .surahName), (0.3, .basmalah), (8.0, .basmalah), (8.85, .verse(1)),
                  (22.0, .verse(1)), (23.88, .verse(2)), (9999, .verse(30))])
func lineAt(time: Double, line: VerseTimeline.Line)
@Test func istiadhaShowsTheSurahName()
@Test func aRepeatedVerseStartsItsProgressAgain()
@Test func nextChangeIsTheNextStart()                  // after 10 → 23.88; after the last → nil
@Test func previousGoesToTheStartOfThisVerseFirst()    // over 3 s in: its own start; otherwise the one before
@Test func aLengthOneAndAHalfSecondsAwayGivesNil()     // 0.9 s away gives a timeline
@Test func seekingBackGivesTheEarlierVerse()           // Review Focus 2
@Test func withAnEntryForTheBasmalahVerse1ComesWithoutIt()   // 67, and 95 for the extra mark
@Test func withoutThatEntryVerse1IsTheWholeLineOfTheFile()   // the same timings without verse 0
@Test func fatihaAndTawbaShowVerse1AsInTheFile()             // with an entry 0 too, which then shows the surah's name
```
- [ ] **Step 2: Run, FAIL. Step 3: Implement** with a binary search on starts. **Step 4: Run, PASS.**
- [ ] **Step 5: Commit** "Find the verse at a moment of a recitation".

### Task 4: Recognising a recitation

**Files:** Create `Quran/RecitationMatcher.swift`. Test: `RecitationMatcherTests.swift`.

**Interfaces:**
- Produces:
```swift
public struct TrackInfo: Hashable, Sendable { public var title, artist, album: String; public var length: TimeInterval }
public enum TrackKind: Equatable, Sendable { case song, unknownRecitation, recitation(reciter: Reciter.ID, surah: Int) }
public struct RecitationMatcher: Sendable {
    public init(reciters: [Reciter])
    public func kind(of track: TrackInfo) -> TrackKind
}
```

- [ ] **Step 1: Write the failing tests:**

```swift
@Test(arguments: [
  ("Surat Al Mulk", "El sheikh Al Hussary", 673, .recitation("mahmoud-husary/r1", 67)),
  ("Surat Ar Rahman", "El sheikh Al Hussary", 1030, .recitation("mahmoud-husary/r1", 55)),
  ("Surat Al Kahf", "Mohamed Siddiq El-Minshawi", 2102, .recitation("muhammad-minshawi/r1", 18)),
  ("Yasin Suresi", "Mohamed Siddiq El-Minshawi", 953, .recitation("muhammad-minshawi/r1", 36)),
  ("Surah Yaseen", "Maher Al Mueaqly", 696, .recitation("maher-muaiqly/r1", 36)),
  ("067 - Al-Mulk", "Mishary Rashid Alafasy", 455.47, .recitation("mishary-alafasy/r1", 67)),
  ("سورة الملك", "محمود خليل الحصري", 673, .recitation("mahmoud-husary/r1", 67)),
  ("Al-Mulk (الملك)", "Mahmoud Khalil Al-Hussary", 651, .unknownRecitation),
  ("Surah Al-Mulk", "Abdul Rahman Al-Sudais", 357, .unknownRecitation),
  ("Surah Al Mulk", "Someone Else", 455, .unknownRecitation),
  ("Holy Quran, part 3", "Various", 1200, .unknownRecitation),
  ("القمر", "مطرب", 240, .song), ("Maryam", "A Singer", 200, .song), ("Yellow", "A Band", 260, .song)])
func recognises(title: String, artist: String, length: Double, kind: TrackKind)
@Test func maherAtTwoSecondsAwayIsUnknown()            // al-Mulk 324 s against 326 s
@Test func everySurahIsFoundByItsOwnNames()            // Arabic and English names from quran-pages.json
@Test func aTitleThatFitsTwoSurahsIsUnknown()          // two candidates with the same length
```
Where the release's length differs from these, fix the test's length from `recitations.json`, never the 1 second limit.
- [ ] **Step 2: Run, FAIL. Step 3: Implement.** A surah is found by "surah" and its spellings followed by a number or name, a leading three-digit number, or its name when the artist is a known reciter. Latin names are compared by consonants after dropping the article and doubled letters. Several candidates are allowed; reciter and length decide, and two that fit mean unknown.
- [ ] **Step 4: Run, PASS. Step 5: Commit** "Recognise Quran recitations in other players".

### Task 5: Lyrics rules

**Files:** Create `Quran/SyncedLyrics.swift`. Test: `SyncedLyricsTests.swift`.

**Interfaces:**
- Produces:
```swift
public struct SyncedLyrics: Equatable, Sendable {
    public struct Line: Equatable, Sendable { public let start: TimeInterval; public let text: String }
    public init?(lrc: String)
    public func lines(at time: TimeInterval) -> (current: Line?, next: Line?)
    public func nextChange(after time: TimeInterval) -> TimeInterval?
}
public enum TrackLyrics: Equatable, Sendable { case synced(SyncedLyrics), plain(String) }
public enum LRCLIB {
    public static func getRequest(for track: TrackInfo, version: String) -> URLRequest
    public static func searchRequest(for track: TrackInfo, version: String) -> URLRequest
    public static func lyrics(fromGet data: Data, track: TrackInfo, quranGuard: QuranTextGuard) -> TrackLyrics?
    public static func lyrics(fromSearch data: Data, track: TrackInfo, quranGuard: QuranTextGuard) -> TrackLyrics?
    public static func retryDate(status: Int, retryAfter: String?, now: Date) -> Date?   // 429 and 503
}
```

- [ ] **Step 1: Write the failing tests:** `[01:02.5]`, `[01:02.50]`, `[01:02.500]` and `[01:02]` give 62.5, 62.5, 62.5 and 62; two stamps on one line give two lines in order; tags such as `[ar:…]` are dropped; an empty stamped line clears the text; before the first line only `next` exists; search takes the closest length within 2 seconds, synced before plain; 2.5 seconds away gives nil; a result with a Quran line gives nil, synced or plain; instrumental gives nil; the request has the exact User-Agent and all four values, encoded (`&`, `#`, Arabic); `Retry-After: 30` gives now + 30 and a missing header now + 60.
- [ ] **Step 2: Run, FAIL. Step 3: Implement** against `https://lrclib.net/docs.md` (`/api/get`, then `/api/search` on 404). **Step 4: Run, PASS.**
- [ ] **Step 5: Commit** "Choose lyrics by length and keep Quran text out".

### Task 6: Player rules

**Files:**
- Create: `Quran/QuranSession.swift`, `Quran/PlaybackHandover.swift`
- Modify: `Alerts/AdhanSoundSession.swift`, `Alerts/PlaybackInterruption.swift`
- Test: `QuranSessionTests.swift`, `PlaybackHandoverTests.swift`; extend `AdhanSoundSessionTests.swift`

**Interfaces:**
- Produces:
```swift
public enum QuranItem: Hashable, Codable, Sendable { case station(QuranStation.ID), surah(reciter: Reciter.ID, number: Int) }
public struct QuranSession: Equatable, Sendable {
    public enum Phase: Equatable, Sendable { case idle, connecting, playing, stopped, failed }
    public enum Effect: Equatable, Sendable {
        case open(QuranItem, at: TimeInterval, attempt: Int), closeStream, pause, resume
        case retry(after: TimeInterval, attempt: Int), takeSlot, releaseSlot
    }
    public private(set) var item: QuranItem?
    public private(set) var phase: Phase
    public private(set) var attempt: Int                    // grows with every open; older answers are ignored
    public mutating func choose(_ item: QuranItem, adhanSounds: Bool) -> [Effect]
    public mutating func play(adhanSounds: Bool) -> [Effect]
    public mutating func adhanBegan(at place: TimeInterval) -> [Effect]   // from connecting, playing or waiting to retry
    public mutating func adhanEnded(resume: Bool) -> [Effect]
    public mutating func stop(at place: TimeInterval) -> [Effect]
    public mutating func engineStarted(attempt: Int)
    public mutating func engineFailed(attempt: Int, at place: TimeInterval) -> [Effect]
    public mutating func retryDue(attempt: Int) -> [Effect]
    public mutating func reachedEnd(attempt: Int) -> [Effect]
    public mutating func otherMusicStarted(at place: TimeInterval) -> [Effect]
}
public struct PlaybackHandover: Sendable {
    public init(ownBundleID: String)
    public mutating func tookSlot(sourceIsPlaying: Bool)
    public mutating func sourceReported(bundleID: String, isPlaying: Bool) -> Bool   // true: other music started
}
// AdhanSoundSession
public mutating func stoppedByUser()
public mutating func startAfterwards()          // something was chosen while the adhan sounds
```

- [ ] **Step 1: Write the failing tests:**

```swift
@Test func choosingTakesTheSlotAndOpens()
@Test func choosingThePlayingStationStopsIt()
@Test func stoppingLiveRadioClosesTheStream()              // play opens it again at 0
@Test func aSurahResumesWhereItStopped()                   // pause, then resume, no new open
@Test func aLateAnswerFromTheFirstStationIsIgnored()       // Review Focus 1
@Test func retriesThreeTimesThenFails()                    // waits 3, 9, 18 s; then .failed
@Test func aSuccessfulStartResetsTheRetries()
@Test func aSurahContinuesFromItsPlaceAfterAFailure()      // Review Focus 4
@Test func stoppingWhileRetryingCancelsTheRetry()          // retryDue gives []
@Test func theEndOfASurahReleasesTheSlot()
@Test func otherMusicPausesReleasesAndKeepsThePlace()
@Test func choosingDuringTheAdhanTakesTheSlotWithoutOpening()
@Test func playDuringTheAdhanOpensNothingUntilItEnds()     // Home's button and media keys; stop after it cancels
@Test func theAdhanBetweenTwoRetriesCancelsTheRetry()      // Review Focus 5: retryDue gives []; adhanEnded(resume: true) opens
@Test func waitingToRetryIsConnecting()
// handover
@Test func thePausedSourceStillReportingPlayingIsNotOtherMusic()
@Test func playingAfterAPauseIsOtherMusic()
@Test func ownReportsCountAsTheSourceBeingQuiet()          // Now Playing moves from Spotify to Sakina, then back
// adhan session
@Test func aStationStoppedDuringTheAdhanStaysStopped()
@Test func aStationChosenDuringTheAdhanStartsAfterIt()     // also when nothing played before
@Test func anAdhanThatEndsInSleepStartsNothing()
```
- [ ] **Step 2: Run, FAIL. Step 3: Implement. Step 4: Run all package tests, PASS** (the existing adhan tests unchanged).
- [ ] **Step 5: Commit** "Add the rules for playing Quran audio".

### Task 7: The player in the app

**Files:**
- Create: `boringNotch/Sakina/Quran/QuranAudioEngine.swift`, `QuranPlayer.swift`, `QuranArtwork.swift`
- Modify: `boringNotch/models/PlaybackState.swift`, `boringNotch/managers/MusicManager.swift`, `boringNotch/Sakina/Prayer/AdhanController.swift`, `boringNotch/Sakina/Settings/SakinaDefaults.swift`, 4a's music and face sources in `boringNotch/Sakina/Notch/Activities/`

**Interfaces:**
- Consumes: Tasks 2, 3 and 6.
- Produces:
```swift
@MainActor protocol QuranAudioEngine: AnyObject {
    var place: TimeInterval { get }
    var length: TimeInterval? { get }
    var onStarted: (() -> Void)? { get set }
    var onEnded: (() -> Void)? { get set }
    var onFailed: (() -> Void)? { get set }
    func open(_ url: URL, at place: TimeInterval)
    func pause(); func resume(); func close()
    func seek(to place: TimeInterval)
    func setVolume(_ volume: Float)
}
@MainActor @Observable final class QuranPlayer: MediaControllerProtocol {
    static let shared: QuranPlayer
    init(engine: any QuranAudioEngine)
    var item: QuranItem? { get }
    var phase: QuranSession.Phase { get }
    var timeline: VerseTimeline? { get }
    func choose(_ item: QuranItem)
}
// PlaybackState: var isLive = false, var isConnecting = false (both in ==)
// MusicManager: @Published var isLive, isConnecting; func showQuranPlayer(_:), func hideQuranPlayer()
// Defaults: lastSurah: Int = 1, defaultReciter: Reciter.ID = "mahmoud-husary/r1", showsVerses: Bool = true
```

- [ ] **Step 1: Split the active controller in `MusicManager`:** `sourceController` (the user's, always connected) and `quranPlayer: QuranPlayer?`; `activeController` returns the second when present. Every use of the old stored property in `createController`, `setActiveController` and `destroy` now means `sourceController`. While Sakina holds the slot, source states go to `PlaybackHandover` and not to the screen. `hideQuranPlayer()` applies the source's last state at once.
- [ ] **Step 2: Write `AVPlayerEngine`** and `QuranPlayer`. Taking the slot first pauses the source, and only if it is playing, then opens. Started means `timeControlStatus == .playing`; failed means the item failed, or 15 seconds waiting. The surah's length goes to `VerseTimeline` once the asset gives it. Next and previous change the station (wrapping, skipping pages) or the verse. Title and artist: "إذاعة القرآن الكريم" and "القاهرة", or surah and reciter. Volume is supported; shuffle, repeat and favourite do nothing.
- [ ] **Step 3: Media keys.** `MPNowPlayingInfoCenter` and `MPRemoteCommandCenter` are set while Sakina holds the slot and cleared when it leaves.
- [ ] **Step 4: Adhan and sleep.** `pausePlayback` counts `isConnecting` as playing. The adhan reaches the player as `adhanBegan` and `adhanEnded`. A stop during the adhan calls `stoppedByUser()`; a choice or play calls `startAfterwards()`. `willSleep` stops the player.
- [ ] **Step 5: The closed notch.** Connecting counts as playing wherever 4a's sources ask: whether music is posted, whether it is active, and whether the face stays away.
- [ ] **Step 6: Build,** then drive the player in the harness with a fake engine and a fake source controller, asserting: Spotify playing → choose Cairo → source paused once, then opened; Spotify starts again → Sakina closed, Home data is Spotify's; adhan during connecting and between two retries → closed, opened again after; play from Home during the adhan → nothing opens until it ends; adhan, stop, adhan ends → nothing opens; surah at 40 s, sleep, wake → stopped at 40 s; quit clears now playing; nothing played for an hour, choose Cairo → music has the wings while connecting and the face is gone. Expected: 0 failures.
- [ ] **Step 7: Commit** "Play Quran radio and surahs in the music slot".

### Task 8: The Quran page

**Files:**
- Create: `boringNotch/Sakina/Quran/QuranPageView.swift`, `StationGrid.swift`, `SurahPicker.swift`, `VerseView.swift`
- Modify: `Worship/WorshipPage.swift` (`case quran`, title "Quran" / "القرآن", icon `dot.radiowaves.left.and.right`), `Worship/WorshipTabView.swift` (five icons of 26 pt, 2 pt apart), `Worship/NotchMenu.swift` (scrolls when longer than the page)

**Interfaces:**
- Produces: `struct VerseView: View { init(timeline: VerseTimeline, surah: Int, size: CGFloat, place: @escaping (Date) -> TimeInterval, isPlaying: Bool, jump: Int) }`, used again in Task 9. `jump` grows whenever the position moves other than by playing; a new value recomputes the line and its wake-up.
- `MusicManager.positionJump: Int` supplies it: it grows when a reported position is more than 0.5 seconds from the estimated one, and at every seek from Sakina.

- [ ] **Step 1: Radio.** Three columns, scrolling with `ScrollArea`, national stations first. A tile shows play, stop, a spinner or "Not answering, try again" / "مش بترد، جرّب تاني"; a page station has `arrow.up.right` and opens the browser.
- [ ] **Step 2: Surahs.** Reciter and surah menus, play button, and the notice from the mockup with a link to mp3quran.net. A reciter chosen here is kept for next time; Settings changes the same value.
- [ ] **Step 3: The verse.** As in mockup 3. `VerseView` schedules one wake-up for `nextChange` while playing and none otherwise. A long verse scrolls so that its last line is visible at 90 % of its time; scrolling by hand stops that until the line changes. With Reduce Motion it moves a line at a time without animation (`NotchMotion` from 4a). Previous verse, pause and next verse sit below; the close button goes back to the choice and the surah plays on. A surah without verses shows its name and "No verse times for this recording" / "مفيش توقيت آيات للتسجيل ده".
- [ ] **Step 4: Render** the grid, a connecting, a failed and a playing tile, the pickers with an open menu, verses 67:2, 2:282 at three moments, the basmalah, 95:1, and a surah without verses, in both languages. Compare with the mockup, and check that no mark of 2:282 is cut. Assert that next and previous verse change the line at once.
- [ ] **Step 5: Commit** "Add the Quran page to the Prayer tab".

### Task 9: Home and the line under the artist

**Files:**
- Create: `boringNotch/Sakina/Quran/TrackText.swift`, `TrackTextView.swift`
- Modify: `boringNotch/components/Notch/NotchHomeView.swift`, `boringNotch/managers/MusicManager.swift` (remove its lyrics properties and functions)

**Interfaces:**
- Consumes: Tasks 3, 4, 5, `VerseView`, `MusicManager.estimatedPlaybackPosition(at:)`.
- Produces:
```swift
@MainActor @Observable final class TrackText {
    enum Content: Equatable { case none, loading, verses(VerseTimeline, surah: Int), lyrics(TrackLyrics) }
    init(fetch: @escaping (URLRequest) async throws -> (Data, HTTPURLResponse), appleMusicLyrics: @escaping () async -> String?)
    private(set) var content: Content
    func trackChanged(_ track: TrackInfo, bundleID: String?)
}
```

- [ ] **Step 1: `TrackText`.** Waits 1 second for title and length to settle, then: Sakina's own surah gives its timeline and a station nothing; a recitation gives verses if `showsVerses`, or nothing, and never a request; a song asks LRCLIB if `enableLyrics`, and falls back to Music's own lyrics after the guard. A new track cancels the old request, so at most one runs. Nothing is sent before a `retryDate`. Answers, "nothing found" included, are kept for the session, at most 100.
- [ ] **Step 2: Check it in the harness** with a fake `fetch`, asserting: three tracks in one second send one request (Review Focus 3); a slow answer for track 1 after track 2 began changes nothing; a recitation sends none; lyrics off sends none; a 429 stops requests until its time; turning lyrics on in the middle of a song fetches it. With a fake source controller, for a verse and for synced lyrics: after a seek forward and one back the line is right within 0.5 seconds, and while paused it stays still and no wake-up is pending (Review Focus 2).
- [ ] **Step 3: The view** replaces the upstream block. A verse takes two lines and scrolls; lyrics show the current line and the next one dimmed; plain lyrics keep upstream's moving line; nothing found shows nothing. Text changes at `nextChange`, not on a 0.25 second timer.
- [ ] **Step 4: Home for our audio.** A live item shows the live mark instead of the slider, and a stop icon. Shuffle, repeat, favourite and the 15 second buttons are dimmed for live. The artwork opens the Quran page (`currentView = .prayer`, `worshipPage = .quran`).
- [ ] **Step 5: Render** mockups 4, 5 and 6, a long verse, with and without the calendar beside it, in both languages. Compare.
- [ ] **Step 6: Commit** "Show verses and lyrics that follow what plays".

### Task 10: Settings → Quran and lyrics

**Files:** Create `boringNotch/Sakina/Quran/QuranSettingsView.swift`. Modify `components/Settings/SettingsView.swift` (new entry "Quran" after Worship; the lyrics toggle leaves Media), `Settings/SettingsNavigation.swift` (`showQuranSettings()`).

- [ ] **Step 1: Build the section** from mockup 8: verses, lyrics with "Sends title, artist, album and length to LRCLIB", default reciter, credits with links to tanzil.net, mp3quran.net and lrclib.net.
- [ ] **Step 2: Render in both languages,** compare, check that the existing `enableLyrics` value is kept.
- [ ] **Step 3: Commit** "Add Quran and lyrics settings".

### Task 11: The helper ends with the app

**Files:** Modify `mediaremote-adapter/mediaremote-adapter.pl`, `boringNotch/MediaControllers/NowPlayingController.swift`. Create `tools/adapter/test_lifetime.py`.

- [ ] **Step 1: Write the failing test.** It starts the script with `stream` and a pipe as standard input through a middle process, then in one case closes the pipe and in the other kills the middle process with `SIGKILL`. Both times none of the processes it started is alive after 2 seconds. It looks only at the process IDs it started, never at names: the user's Sakina has a helper of its own that must not be touched. Run `python3 -m unittest discover -s tools/adapter`. Expected: FAIL.
- [ ] **Step 2: Implement.** For `stream` only, the script forks a child that closes its output, blocks reading standard input, and at its end sends `TERM` to the script and exits. No polling. The app gives the helper a pipe as standard input and keeps the writing end; the controller's `deinit` closes it.
- [ ] **Step 3: Run the test,** expected: OK. Then check with the harness that changing the music source twice leaves one helper under the harness's own process ID. This test runs locally, not in CI.
- [ ] **Step 4: Commit** "End the now playing helper with the app".

### Task 12: Whole-feature check

- [ ] **Step 1: Everything:** package tests, `tools/quran`, `tools/worship`, `tools/adapter`, Debug and Release builds.
- [ ] **Step 2: README** in English and Arabic: the feature, the sources, what leaves the Mac, and that verses need a known recording.
- [ ] **Step 3: Idle check in the harness:** nothing playing means no player, no pending wake-up and no request from the new code.
- [ ] **Step 4: Final review** of the whole branch, one fix wave, then the PR against `main` with `--repo obadasemary/sakina`.
- [ ] **Step 5: The user's trial on the real notch,** after they agree to replace their running app: hear and confirm each national station (an unconfirmed one is removed), a surah with its verses, a Quran track in Spotify and in Music, a song with lyrics, media keys, an adhan test during radio, sleep, and quitting with no helper left.
- [ ] **Step 6: Merge** only after the trial, with green checks on the exact head commit and `--match-head-commit`.

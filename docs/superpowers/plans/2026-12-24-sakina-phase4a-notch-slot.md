# Sakina Phase 4a: Notch Slot Arbiter Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace the `if / else` chain that picks what the closed notch shows with one tested arbiter that every phase can post to, and honor Reduce Motion in the notch.

**Architecture:** `NotchSlot` in `SakinaKit` is a pure list of requests that computes the winner for each screen. `NotchSlotController` in the app holds it, knows the screens, keeps one timer and hands each result to the activity's content. `ContentView` draws whatever wins and names no activity.

**Tech Stack:** Swift 6 package, SwiftUI, Combine, Defaults, macOS 14+, Xcode 26.3, Swift Testing.

**Spec:** `docs/superpowers/specs/2026-12-24-sakina-notch-slot-design.md`

## Before starting

- The coordinator has given the turn, phase 7's lock screen fix is merged (PR #5, `c1529e1`), and this unpushed branch is rebased on it. Names below are checked against that commit.
- `ScreenLock` is in `boringNotch/Sakina/ScreenLock.swift`: `ScreenLock.shared.isLocked`, and `onChange { isLocked in }` for any number of observers. On a lock, `AppDelegate.screenLockChanged` closes every model with `close(force: true)`, then closes all windows, so no notch exists while the Mac is locked.

## Global Constraints

- The notch looks the same as before, except the differences listed in Task 2.
- The arbiter never plays, pauses or resumes audio.
- With nothing posted, or only `untilWithdrawn` requests, the controller has no timer.
- `ContentView` has no branch for a specific activity.
- Existing callers of `toggleSneakPeek` and `toggleExpandingView` stay as they are, so upstream merges stay easy.
- Rules go in `Packages/SakinaKit/Sources/SakinaKit/Notch/`, app code in `boringNotch/Sakina/Notch/`. Files in `boringNotch/Sakina` join the target by themselves: no project file edits.
- No new strings, settings, packages or app-side test target.
- No explanatory comments. Commit subjects under 72 characters, a blank line, then a body with what and why.
- Package tests: `swift test --package-path Packages/SakinaKit`. App build: `xcodebuild -project boringNotch.xcodeproj -scheme boringNotch -configuration Debug -destination 'platform=macOS' -derivedDataPath build/dd CODE_SIGNING_ALLOWED=NO build`, expecting `** BUILD SUCCEEDED **`. Check for 20 GiB free and no running `xcodebuild` first.
- Never open a second Sakina with a visible window, touch the user's running app, make sound, or lock the Mac. Views are checked with the off-screen harness, which is never committed.

## Review Focus

1. **The volume keys are pressed during the adhan.** The bar shows for a moment, the adhan's line and its Stop button return, and the sound never changes. Pinned in Tasks 1 and 4.
2. **A display is connected or removed while an alert shows.** The alert appears on the new notch and still ends. Pinned in Tasks 1 and 3.
3. **A prayer alert or late notice comes while the Mac is locked or asleep.** It waits and gets its full 30 seconds after unlock. Pinned in Tasks 1 and 4.
4. **An activity ends while something covers it,** such as music stopping during the adhan. It does not come back. Pinned in Task 1.
5. **The notch is opened and closed during a silent prayer alert.** The alert moves to the header and back, and its 30 seconds do not start again. Pinned in Tasks 1 and 4.

## Files

| File | Responsibility |
|---|---|
| `SakinaKit/Notch/NotchRequest.swift` | Request, levels, places, screen, layout, events |
| `SakinaKit/Notch/NotchSlot.swift` | The rule that picks the winners |
| `SakinaKit/Notch/ExistingActivities.swift` | Ids and requests of what the notch shows today |
| `boringNotch/Sakina/Notch/NotchSlotController.swift` | Holds the slot, screens, timer, content registry |
| `boringNotch/Sakina/Notch/NotchActivityContent.swift` | Protocol, `NotchWings`, `NotchContext` |
| `boringNotch/Sakina/Notch/NotchSlotViews.swift` | Draws the winning wings, row and header |
| `boringNotch/Sakina/Notch/NotchMotion.swift` | Reduce Motion |
| `boringNotch/Sakina/Notch/Activities/` | `MusicActivity` (with the song title line), `PowerActivity`, `HUDActivity`, `FaceActivity` |
| `boringNotch/Sakina/Prayer/AdhanActivity.swift`, `Worship/DhikrActivity.swift` | Content for our own two |

---

### Task 1: The rule

**Files:**
- Create: `Packages/SakinaKit/Sources/SakinaKit/Notch/NotchRequest.swift`, `NotchSlot.swift`
- Test: `Packages/SakinaKit/Tests/SakinaKitTests/NotchSlotTests.swift`

**Interfaces:**
- Produces: the public types of the spec's "What a request says" and "Interface" sections, with these exact names:
```swift
public struct NotchActivityID: RawRepresentable, Hashable, Sendable, ExpressibleByStringLiteral { public let rawValue: String }
public enum NotchPriority: Int, Comparable, CaseIterable, Sendable {
    case reminder, companion, status, timer, nowPlaying, notice, timely, adhan, hud, system   // lowest first
}
public enum NotchPlace: Sendable { case wings, row, header }
public struct NotchRequest: Equatable, Sendable {
    public init(id: NotchActivityID, priority: NotchPriority, places: Set<NotchPlace>, isActive: Bool = true,
                lifetime: Lifetime = .untilWithdrawn, whenBlocked: WhenBlocked = .wait(until: nil),
                visibility: Visibility = .always, blocksHoverOpen: Bool = false)
}
public struct NotchScreen: Hashable, Sendable {
    public init(id: String, isOpen: Bool = false, isNotchHidden: Bool = false, isFullScreen: Bool = false,
                isLocked: Bool = false, allowedWhileLocked: Set<NotchActivityID> = [])
}
public struct NotchMoment: Sendable { public init(date: Date, awakeTime: TimeInterval) }
public enum NotchEndReason: Sendable { case expired, skipped, waitedTooLong }
public enum NotchEvent: Equatable, Sendable { case shown(NotchActivityID), ended(NotchActivityID, NotchEndReason) }
public struct NotchSlotLayout: Equatable, Sendable { public let wings, sharedTimer, row, header: NotchActivityID?; public let blocksHoverOpen: Bool }
public struct NotchSlot: Sendable {
    public init()
    public mutating func post(_ request: NotchRequest, at now: NotchMoment)
    public mutating func withdraw(_ id: NotchActivityID)
    public mutating func update(screens: [NotchScreen], at now: NotchMoment) -> [NotchEvent]
    public func layout(on screen: NotchScreen) -> NotchSlotLayout
    public func delayUntilNextChange(at now: NotchMoment) -> TimeInterval?
}
```

Rules the spec leaves to this plan:
- "Visible" means shown in any place on any screen. A request that moves from the wings to the header stays visible, so its time runs on.
- With no screens, `skip` requests end and `wait` requests are kept.
- `unlessNotchHidden` needs `isNotchHidden` false. `neverInFullScreen` needs both `isNotchHidden` and `isFullScreen` false, as the dhikr line does today.
- Posting an id again gives a new `shown` event once it is visible, because it may carry a new alert. On `timely` it keeps its place in the queue.
- A withdrawn request gives no event: its source already knows.
- `until` ends a request only while it is not visible.
- `delayUntilNextChange` covers the visible `seconds` requests and the `until` of the waiting ones.

- [ ] **Step 1: Write the failing tests.** Helpers: `slot(_ requests…)`, `at(_ seconds)` (date and awake time move together), one closed screen `main`.

```swift
@Test func theHighestLevelTakesTheWings()                  // one request per level, removed from the top down: each next one wins
@Test func anInterruptedActivityComesBack()                // nowPlaying + adhan -> adhan; withdraw adhan -> nowPlaying
@Test func anActivityWithdrawnWhileCoveredStaysAway()      // nowPlaying + adhan; withdraw both, music first -> wings == nil
@Test func aTaskAlertWaitsForTheAdhanAndGetsItsFullTime()  // task 30 s shown at 0, adhan at 10...200 -> events: ended none; shown again at 200; expired at 230
@Test func aTaskThatEndedWhileWaitingIsDropped()           // wait(until: 60), adhan until 200 -> ended(task, .waitedTooLong) at 60
@Test func untilDoesNotCutAVisibleAlert()                  // shown at 50, until 60, 30 s -> expired at 80
@Test func timelyAlertsShowInOrder()                       // "a" then "b": a until 30, then b until 60; reposting b at 5 does not move it ahead
@Test func elsewhereTheNewestWins()                        // two system requests
@Test func aPlayingPlayerBeatsANewerPausedOne()            // radio active posted first, music inactive posted second -> radio
@Test func postingAgainRestartsTheTime()                   // hud 1.5 s at 0 and at 1 -> visible at 2, expired at 2.5, two shown events
@Test func aSkippedRequestNeverComesBack()                 // dhikr under adhan -> ended(dhikr, .skipped)
@Test func aCoveredSkipRequestEnds()                       // power 3 s, covered by a newer system request -> .skipped
@Test func aRowWithWingsNeedsBoth()                        // task [.wings, .row] under adhan -> row == nil
@Test func theVolumeBarCoversATaskRowWithoutCoveringTheTask() // wings == task, row == hud, no new shown event afterwards
@Test func alertsKeepTheRowClear()                         // song title or dhikr with wings held by timely, adhan, hud, system -> row == nil; by notice -> row shows
@Test func runningTimerSharesWithMusic()                   // wings == music, sharedTimer == timer; paused timer -> sharedTimer == nil
@Test func nothingElseSharesTheWings()                     // timer under adhan, task, notice -> sharedTimer == nil
@Test func theOpenNotchUsesTheHeader()                     // power without header + adhan with header, open -> header == adhan, wings == nil
@Test func openingTheNotchDoesNotRestartAnAlert()          // 30 s shown at 0, open at 10, closed at 20 -> expired at 30, one shown event
@Test func hiddenAndFullScreenFollowVisibility()           // 3 visibilities x hidden x full screen, all 12 values
@Test func screensDecideSeparately()                       // one full screen, one not: music only on the second, one shown event
@Test func anAlertSurvivesANewDisplay()                    // second screen added at 10 -> both show it, expired at 30
@Test func withoutAScreenOnlyWaitingRequestsRemain()       // screens [] -> dhikr skipped; late notice shown at 100 when a screen returns, expired at 130
@Test func sleepDoesNotUseUpAnAlert()                      // date +3600, awake +0 -> still visible, same delay left
@Test func aLockedScreenConsidersOnlyItsList()             // timely + nowPlaying, locked, allowed [music] -> music; allowed [] -> nil
@Test func hoverIsBlockedOnlyByWhatIsVisible()             // blocking adhan visible -> true; blocking title hidden under adhan does not count by itself
@Test func nothingDueMeansNoDelay()                        // untilWithdrawn only -> nil; empty -> nil
```
- [ ] **Step 2: Run them.** Expected: FAIL, `cannot find 'NotchSlot' in scope`.
- [ ] **Step 3: Implement.** Keep each request with its order number and the awake time at which it became visible, or nil. `update` applies expiry, computes every screen's layout, then marks what became visible and what was covered; it repeats until nothing changes, because ending one request can reveal another.
- [ ] **Step 4: Run all package tests.** Expected: PASS.
- [ ] **Step 5: Commit** "Add the rule that picks what the notch shows".

### Task 2: Today's activities, proven equal

**Files:**
- Create: `Packages/SakinaKit/Sources/SakinaKit/Notch/ExistingActivities.swift`
- Test: `Packages/SakinaKit/Tests/SakinaKitTests/ExistingActivitiesTests.swift`

**Interfaces:**
- Consumes: Task 1.
- Produces:
```swift
extension NotchActivityID { static let power, hud, adhan, music, songTitle, face, dhikr: NotchActivityID }  // public; raw values "power", "hud", …, "song-title"
extension NotchRequest {   // all public
    static func power() -> NotchRequest
    static func hud(inline: Bool, showsInOpenNotch: Bool, for duration: TimeInterval) -> NotchRequest
    static func prayerAlert(isAdhan: Bool) -> NotchRequest
    static func music(isPlaying: Bool) -> NotchRequest
    static func songTitle(for duration: TimeInterval) -> NotchRequest
    static func face() -> NotchRequest
    static func dhikr() -> NotchRequest
}
```

| Request | Level | Places | Time | Blocked | Visibility | Blocks hover |
|---|---|---|---|---|---|---|
| `power` | system | wings | 3 s | skip | always | no |
| `hud` | hud | wings if inline, else row; header if `showsInOpenNotch` | given | skip | always | yes |
| `prayerAlert` | adhan | wings, header | adhan: until withdrawn; silent and late: 30 s (`PrayerAlertQueue.noticeDuration`) | wait | always | yes |
| `music` | nowPlaying | wings | until withdrawn; `isActive` = playing | wait | unless hidden | no |
| `songTitle` | nowPlaying | row | given | skip | unless hidden | yes |
| `face` | companion | wings | until withdrawn | wait | unless hidden | no |
| `dhikr` | reminder | row | 8 s | skip | never in full screen | no |

- [ ] **Step 1: Write the table test.** `LegacyState` holds `power, powerNoticesOn, adhan, music, face, dhikr, inline, hudInHeader, isHidden, isFullScreen, isOpen: Bool` and `sneak: none / hud / title`. Today one variable holds the HUD or the title, so they never coexist, and the adhan refuses the title. The oracle is a copy of today's chain:
```swift
func legacy(_ s: LegacyState) -> NotchSlotLayout {
    let title = s.sneak == .title && !s.adhan, hud = s.sneak == .hud
    let wings: NotchActivityID? =
        s.isOpen ? nil
        : s.power && s.powerNoticesOn ? .power
        : hud && s.inline ? .hud
        : s.adhan ? .adhan
        : !s.power && s.music && !s.isHidden ? .music
        : !s.power && !s.music && s.face && !s.isHidden ? .face
        : nil
    let row: NotchActivityID? =
        s.isOpen ? nil
        : hud && !s.inline ? .hud
        : title && !s.isHidden ? .songTitle
        : s.dhikr && !s.isHidden && !s.isFullScreen && !hud && !title && !s.adhan && !(s.power && s.powerNoticesOn) ? .dhikr
        : nil
    let header: NotchActivityID? = !s.isOpen ? nil : hud && s.hudInHeader ? .hud : s.adhan ? .adhan : nil
    return NotchSlotLayout(wings: wings, sharedTimer: nil, row: row, header: header, blocksHoverOpen: hud || title || s.adhan)
}
```
`requests(for: LegacyState)` posts what the sources will post: `power` only when `powerNoticesOn`, `face` only without music.
```swift
@Test func theArbiterChoosesWhatTheChainChose()            // all 6,144 states, closed: wings, row, hover; open: header. Skips exactly the states below
@Test func musicStaysWhenPowerNoticesAreOff()              // power, notices off, music -> old nil, new music (same for the face)
@Test func theSongTitleHidesUnderAPowerNotice()            // old .songTitle, new nil
@Test func onlyVisibleThingsBlockHover()                   // title while hidden; title, adhan or inline HUD under a power notice -> old true, new false
```
- [ ] **Step 2: Run them.** Expected: FAIL, `type 'NotchRequest' has no member 'power'`.
- [ ] **Step 3: Implement the table above.**
- [ ] **Step 4: Run all package tests.** Expected: PASS. A failing state outside the three listed differences is a bug in Task 1 or the table, not a new difference.
- [ ] **Step 5: Commit** "Describe today's notch activities as requests".

### Task 3: The controller and the views

Nothing uses them yet, so the notch does not change.

**Files:**
- Create: `NotchSlotController.swift`, `NotchActivityContent.swift`, `NotchSlotViews.swift` in `boringNotch/Sakina/Notch/`
- Modify: `boringNotch/boringNotchApp.swift` (`createBoringNotchWindow`, `cleanupWindows`, the removed-screen loop in `adjustWindowPosition`)

**Interfaces:**
- Consumes: Task 1.
- Produces:
```swift
@MainActor @Observable final class NotchSlotController {
    static let shared: NotchSlotController
    init()
    func register(_ content: any NotchActivityContent)
    func post(_ request: NotchRequest)
    func withdraw(_ id: NotchActivityID)
    func attach(_ vm: BoringViewModel)
    func detach(_ vm: BoringViewModel)
    func layout(on screen: NotchScreen) -> NotchSlotLayout
    func layout(for vm: BoringViewModel) -> NotchSlotLayout      // from the model's state right now
    func content(_ id: NotchActivityID) -> (any NotchActivityContent)?
}
@MainActor protocol NotchActivityContent: AnyObject {
    var id: NotchActivityID { get }
    func wings(in context: NotchContext) -> NotchWings?
    func row(in context: NotchContext) -> AnyView?
    func header(in context: NotchContext) -> AnyView?
    func shown()
    func ended(_ reason: NotchEndReason)
}                                                                // everything but `id` has an empty default
struct NotchContext { let vm: BoringViewModel; let albumArt: Namespace.ID; @Binding var isHovering: Bool; @Binding var gestureProgress: CGFloat }
enum NotchWings {
    case sides(width: CGFloat?, gap: CGFloat, leading: AnyView, trailing: AnyView)   // width nil: the wider side's own size, for both
    case whole(AnyView)                                                              // upstream views that already draw both sides
}
struct NotchSlotWings: View { init(context: NotchContext) }      // the empty closed notch when nothing wins
struct NotchSlotRow: View { init(context: NotchContext) }
struct NotchSlotHeader: View { init(vm: BoringViewModel) }
```

- [ ] **Step 1: Set up the harness and take the "before" pictures.** Copy `pr-harness` from the phase 2 ledger into this plan's ledger folder, point it at this worktree, drop its obsolete patches, and keep its guards (disk floor, one `xcodebuild`, marker string, time limit, windows at -9000). Capture from the window server, in Arabic and English, on a screen with a camera and one without: empty, music playing, music paused, inline song title, title line, face, power, volume in the row, volume inline, adhan, silent alert, late notice, dhikr, dhikr with music, and open with HUD, with adhan, with neither. Save the visible black width and height of each as text.
- [ ] **Step 2: Build the controller.** `attach` follows the published values of `notchState`, `hideOnClosed` and `screenUUID`, and `FullscreenMediaDetector.shared.fullscreenScreens`, where `"Main"` counts for every screen. Every post, withdraw, screen change, wake (`NSWorkspace.didWakeNotification`) and clock change runs one pass: `update`, then deliver the events, then arm one `Task` for `delayUntilNextChange` on the suspending clock. `awakeTime` is `ProcessInfo.processInfo.systemUptime`. A post made inside `shown()` or `ended(_:)` is applied after the current events are delivered. The slot changes inside `withAnimation(.smooth)`.
- [ ] **Step 3: Attach the models.** `createBoringNotchWindow` attaches its model; every place that closes a window detaches the model it belonged to. Locking therefore leaves no screen, and unlocking brings one back.
- [ ] **Step 4: Build the views.** Shared wings take `leading` from the winner, `trailing` from the timer, and the larger width. Content is passed by value into the view, so it does not go blank while it fades out. Wings change with `.transition(.opacity)`.
- [ ] **Step 5: Check in the harness** with made-up activities, hosting the three views directly:
```
a 30 s alert ends by itself, and no timer is armed afterwards
an alert survives detach + attach of its screen, and still ends
two models: one full screen, one not -> music on the second only
an ended(_:) that posts the next alert shows it, with no lost or doubled event
music + running timer: artwork and time on the two sides, centered on the camera
```
- [ ] **Step 6: Build, run the package tests, commit** "Add the controller and views for the notch slot".

### Task 4: Move everything to the slot

One commit, because the old exceptions refer to each other.

**Files:**
- Create: the files under `Activities/`, `boringNotch/Sakina/Prayer/AdhanActivity.swift`, `boringNotch/Sakina/Worship/DhikrActivity.swift`
- Modify: `ContentView.swift`, `BoringViewCoordinator.swift`, `models/BoringViewModel.swift` (`close(force:)`), `components/Notch/BoringHeader.swift`, `Sakina/Prayer/AdhanController.swift`, `AdhanSneakView.swift`, `Sakina/Worship/DhikrReminder.swift`, `DhikrReminderView.swift`, `boringNotchApp.swift` (registration)

**Interfaces:**
- Consumes: Tasks 1 to 3.
- Produces: `NotchActivities.start()`, called once in `applicationDidFinishLaunching` before the first window; it registers all content and starts the music and face sources. In `BoringViewCoordinator`: `func hideSneakPeek()`.

- [ ] **Step 1: Coordinator.** Keep the signatures of `toggleSneakPeek` and `toggleExpandingView`.
  - `toggleSneakPeek` posts `.hud(inline: Defaults[.inlineHUD], showsInOpenNotch: Defaults[.showOpenNotchHUD], for: duration)` or, for `.music` in the standard style, `.songTitle(for: duration)`; status false withdraws. `sneakPeek` stays as the value the views read. `sneakPeek.show` turns false when the request ends, because the shortcut toggles on it.
  - `toggleExpandingView(.battery)` posts `.power()` when `showPowerStatusNotifications` is on. `expandingView` and its 3 seconds remain only for the inline song title.
  - Delete `setAdhanShowing`, `isAdhanShowing`, `SneakContentType.adhan`, and the sneak peek's own hide task.
  - `BoringViewModel.close(force:)` calls `hideSneakPeek()`, which withdraws the HUD and the title and nothing else.
- [ ] **Step 2: Music and face sources.** Music is posted while `musicLiveActivityEnabled && (isPlaying || !isPlayerIdle)`, and again only when `isPlaying` changes. The face is posted while `showNotHumanFace && !isPlaying && isPlayerIdle`. `MusicLiveActivity` becomes two sides: artwork and title, sound bars and artist. Both `matchedGeometryEffect` ids stay, so the artwork still flies into Home.
- [ ] **Step 3: Prayer alerts.** `updateNotch()` posts `.prayerAlert(isAdhan:)` whenever `queue.current` changes, and withdraws at nil. `AdhanActivity.shown()` calls `alertShown`, and posts again if that turned a silent alert into a late notice; `ended(.expired)` dismisses the alert that was posted. Remove `expiresWithoutSound` and the call to `DhikrReminder.shared.hide()`. The sound code is not touched.
- [ ] **Step 4: Dhikr.** `show()` picks a phrase and posts `.dhikr()`; `shown()` records it with `didShow`; `ended` clears it. Remove `hideTask`, the adhan check, both uses of `ScreenLock` (a locked Mac has no screen, so the slot skips the request), and `DhikrReminderView.Row` with its room rules. Sleep and turning the reminder off withdraw it.
- [ ] **Step 5: Views.** `NotchLayout` keeps the hello animation, the open header and the open pages; the closed branch is `NotchSlotWings` and `NotchSlotRow`. `BoringHeader` shows `NotchSlotHeader` when `layout(for: vm).header` is set, else its buttons. `handleHover` asks `blocksHoverOpen` in both of its checks. Delete `computedChinWidth`: the strip below a short notch takes the measured width of the visible notch.
- [ ] **Step 6: Search for leftovers.** This finds nothing:
```bash
grep -nE "AdhanController|DhikrReminder|sneakPeek|expandingView|batteryModel|showNotHumanFace|MusicLiveActivity" boringNotch/ContentView.swift
grep -rnE "setAdhanShowing|isAdhanShowing|expiresWithoutSound|computedChinWidth" boringNotch
```
- [ ] **Step 7: Compare with the "before" pictures.** Same states, same languages, both screens. Black width and height match within 0.5 pt. Allowed: the power notice has equal sides. Look at every pair by eye.
- [ ] **Step 8: Play these through in the harness,** muted:
```
adhan, then volume at 5 s: bar for 1.5 s, adhan row and Stop return, adhan sound state unchanged
silent alert, open at 10 s, close at 15 s: gone at 30 s, not shown again as missed
silent alert with no screen for 5 min, then a screen: becomes a late notice, visible 30 s
two late notices: one after the other
dhikr due during the adhan: never appears; the next one is on time
volume key held for 4 s: bar stays, gone 1.5 s after the last press
hover with adhan, HUD, title: stays closed; with music, power, dhikr: opens; click opens in all
music starts and stops during the adhan: nothing left behind afterwards
```
- [ ] **Step 9: Build, run the package tests, commit** "Show every notch activity through the slot".

### Task 5: Reduce Motion

**Files:**
- Create: `boringNotch/Sakina/Notch/NotchMotion.swift`
- Modify: `ContentView.swift`, `NotchSlotController.swift`, `NotchSlotViews.swift`, `BoringViewCoordinator.swift`, `models/BoringViewModel.swift` (`closeHello()`), `components/Live activities/MarqueeTextView.swift`

**Interfaces:**
- Produces:
```swift
@MainActor enum NotchMotion {
    static var isReduced: Bool { get }                                            // NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    static func animation(_ full: Animation, isReduced: Bool = NotchMotion.isReduced) -> Animation?          // nil when reduced
    static func transition(_ full: AnyTransition, isReduced: Bool = NotchMotion.isReduced) -> AnyTransition  // .opacity over 0.2 s when reduced
}
```

- [ ] **Step 1: Implement and use it** for every animation of the notch's own size and content in the files above: opening, closing, hover, slot changes, open pages. With Reduce Motion the notch changes size at once and its content fades; `gestureScale` stays 1.
- [ ] **Step 2: Stand still.** With Reduce Motion, `MarqueeText` shows one copy, cut at the end with "…", in the text's own direction. Read `\.accessibilityReduceMotion` there, so a change applies at once.
- [ ] **Step 3: Check in the harness** with `isReduced` forced on through a patch, not by changing the user's setting. Film opening, closing, the adhan arriving over music, and a long title: the black shape has only its first and last width, never one between. Film the same with it off: the motion is as before.
- [ ] **Step 4: Build Debug and Release, run the package tests, commit** "Honor Reduce Motion in the notch".

## After the tasks

- Whole-branch review, one fix wave, then a PR against `main`.
- **The user's trial on the real notch,** with their approval before their running app is replaced: music in and out of Home, volume keys, plugging in the charger, one adhan with music playing, a real lock and unlock, a second display if they have one, and Reduce Motion on and off.
- Tell the coordinator the merge commit, so phase 3 can start on the merged API.

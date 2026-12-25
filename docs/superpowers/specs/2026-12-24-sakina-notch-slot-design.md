# The notch slot arbiter

Date: 2026-12-24. Status: approved by the user on 2026-12-24.
Phases 3, 5, 6 and 7 can cite the interface below.
Parent design: `2026-12-22-sakina-design.md`. Mockup, section 1:
`../mockups/2026-12-24-phase4-day.html`. Ships as part 4a of
`2026-12-24-sakina-phase4-day-design.md`.

## Intent and why

The closed notch has one place beside the camera and one line below it. Today an
`if / else` chain in `ContentView` picks what goes there, a second copy of the
chain computes the width, and the dhikr reminder and the adhan each add their own
exceptions. Radio, task alerts, timers, headphones and the companion would each
make that worse. The arbiter replaces the chain: every activity asks for the
slot in the same way, and one tested rule decides.

## Goals

- Adding an activity needs no edit to `ContentView`.
- An interrupted activity comes back by itself.
- One source for both the content and the width.
- The rules live in `SakinaKit` and are tested without the app.

## Non-goals

- Sound. The arbiter never plays, pauses or resumes audio.
- User toggles. An alert that is switched off is never posted by its source.
- Background, color and shape of the island (phase 6).
- Deciding which tab opens.

## Approaches

1. **A list of requests and one rule (proposed).** Sources post and withdraw.
   What shows is always computed from the list, so "resume" needs no code: when
   the winner leaves, the next one is simply the winner.
2. **A stack.** Push on interrupt, pop on end. Breaks when a covered activity ends
   or changes first, which music does all the time.
3. **Extend the `if / else` chain.** The least work now, but the width chain, the
   hover rule and the dhikr exceptions grow with every phase.

## The three places

- **Wings:** beside the camera, at the height of the closed notch.
- **Row:** one line that drops below the camera.
- **Header:** the end of the open notch's header. Used only while the notch is open,
  when the other two are not visible.

Each place has its own winner, chosen only among the requests that name it, so a
battery notice without a header view never hides the adhan's. Two rules join the
wings and the row:

- A request that uses both shows its row only while it also holds the wings. A
  volume bar may cover that row for a moment; this does not count as covered.
- While the wings are held by `timely` or higher, the row shows nothing below
  `timely`: no song title, no dhikr. The volume bar still shows.

## Priority

Highest first.

| Level | Used by | Place |
|---|---|---|
| `system` | Battery now; AirDrop, low battery, headphones later | wings |
| `hud` | Volume, brightness, keyboard light, mic | row, or wings with the inline HUD setting |
| `adhan` | Adhan, silent alert, late notice | wings |
| `timely` | Task start, focus or break finished | wings + row |
| `notice` | Small news: link cleaned, keep awake ended (phase 5) | wings |
| `nowPlaying` | Music, Quran radio, the song title line | wings; title line in the row |
| `timer` | Running Pomodoro, timer, stopwatch | wings |
| `status` | Something is on: keep awake (phase 5) | wings |
| `companion` | Upstream's face now, the companion in phase 6 | wings |
| `reminder` | Dhikr reminder | row |

Four levels are not in the parent spec's ladder. `hud` keeps the position it has
today: over the adhan for a second and a half, without touching the sound.
`reminder` is phase 2's dhikr. `notice` and `status` were asked for by phase 5, so
that a cleaned link never covers the adhan or a task.

Within one level:
- `timely` serves requests in the order they came, so no alert is lost;
- every other level prefers an active request to a paused one, then the newest.
  Between two players, that is the one that started playing last.

Posting again with the same `id` replaces the request, makes it the newest and
restarts its time, so the volume bar stays while the key is held. A change that is
only visual, such as a new title, needs no post: the view reads its own data.

## Sharing the wings

When the winner is `nowPlaying` and a `timer` is running, the wings are shared:
artwork on one side, remaining time on the other, in place of the sound bars.
Without this, a Pomodoro is invisible to anyone who works with music on. A paused
timer does not share, and nothing else does.

Both the player and the timer must return `NotchWings.sides`. Content that returns
`.whole` has no side to give away, so nothing is shared.

## What a request says

```swift
public struct NotchRequest: Equatable, Sendable {
    public let id: NotchActivityID            // "adhan", "radio", "timer", …
    public var priority: NotchPriority
    public var places: Set<NotchPlace>        // .wings, .row, .header
    public var isActive: Bool                 // false for a paused player or timer
    public var lifetime: Lifetime
    public var whenBlocked: WhenBlocked
    public var visibility: Visibility
    public var blocksHoverOpen: Bool

    public enum Lifetime { case untilWithdrawn, seconds(TimeInterval) }
    public enum WhenBlocked { case wait(until: Date?), skip }
    public enum Visibility { case always, unlessNotchHidden, neverInFullScreen }
}
```

- **`lifetime`.** `seconds` starts when the request first becomes visible on any
  screen, not when it is posted. Time asleep does not count.
- **`wait`.** Something higher is showing, or every screen is locked: keep the
  request and show it afterwards, unless `until` has passed. If it was already
  showing when it was covered, it comes back for its full time again. Ongoing
  activities use `wait(until: nil)`.
- **`skip`.** Drop the request if it cannot show now, and drop it when covered.
- **`visibility`.** `unlessNotchHidden` follows the "hide in full screen" setting,
  as music does. `neverInFullScreen` stays out of full screen whatever that setting
  says. It also needs a notch that is not hidden, as the dhikr line does today.
- **`blocksHoverOpen`** is for content with something to click or drag. The adhan,
  the HUD and the song title keep blocking hover as today, and task alerts join
  them. A click still opens the notch.

## The lock screen

Asked for by phase 7. A request cannot say that it belongs on the lock screen. The
screen carries the list of activities allowed there, and while it is locked only
those compete. Anything not on the list, including an activity someone forgot to
think about, is treated as blocked, so a task name cannot leak and a task alert
cannot leave the locked notch empty while music plays.

Since phase 7's lock screen fix, the full notch does not exist while the Mac is
locked. In 4a a locked Mac therefore has no screen at all: requests that can wait are
kept until it is unlocked, and the others end. Phase 7 adds its own window as a locked
screen, with the list from its switches. That window reads only the winner's `id` and
draws its own picture; it never uses the views below. Phase 7 must also add its own
way to give the controller that locked screen with its list: today `attach` takes only
a view model.

## Interface

```swift
// SakinaKit: pure, no clock and no timers of its own
public struct NotchSlot: Sendable {
    public mutating func post(_ request: NotchRequest, at now: NotchMoment)
    public mutating func withdraw(_ id: NotchActivityID)
    public mutating func update(screens: [NotchScreen], at now: NotchMoment) -> [NotchEvent]
    public func layout(on screen: NotchScreen) -> NotchSlotLayout
    public func delayUntilNextChange(at now: NotchMoment) -> TimeInterval?
}
public struct NotchMoment: Sendable {
    public let date: Date                     // for wait(until:)
    public let awakeTime: TimeInterval        // for seconds; stops during sleep
}
public struct NotchScreen: Hashable, Sendable {
    public let id: String
    public var isOpen, isNotchHidden, isFullScreen, isLocked: Bool
    public var allowedWhileLocked: Set<NotchActivityID>
}
public struct NotchSlotLayout: Equatable, Sendable {
    public let wings, sharedTimer, row, header: NotchActivityID?
    public let blocksHoverOpen: Bool
}
public enum NotchEndReason: Sendable { case expired, skipped, waitedTooLong }
public enum NotchEvent: Equatable, Sendable {
    case shown(NotchActivityID)
    case ended(NotchActivityID, NotchEndReason)
}

// App: the only type other phases call
@MainActor @Observable final class NotchSlotController {
    static let shared: NotchSlotController
    func register(_ content: any NotchActivityContent)   // once, at launch
    func post(_ request: NotchRequest)
    func withdraw(_ id: NotchActivityID)
    func attach(_ vm: BoringViewModel)                   // the app: a notch window exists
    func detach(_ vm: BoringViewModel)                   // the app: it is gone
    func changeScreens(_ change: () -> Void)             // many of both, as one change
    func layout(for vm: BoringViewModel) -> NotchSlotLayout
    func layout(on screen: NotchScreen) -> NotchSlotLayout
}
@MainActor protocol NotchActivityContent {
    var id: NotchActivityID { get }
    func wings(in context: NotchContext) -> NotchWings?
    func row(in context: NotchContext) -> AnyView?
    func header(in context: NotchContext) -> AnyView?
    func shown()                                         // play a sound, start a notice
    func ended(_ reason: NotchEndReason)
}
enum NotchWings {
    case sides(width: CGFloat?, gap: CGFloat, leading: AnyView, trailing: AnyView)
    case whole(AnyView)
}
```

`NotchWings.sides` has one width for both sides, so the content stays centered on the
camera. Without a width, both are as wide as the wider one. A source may set its own
gap for screens without a camera, as the adhan does. `NotchWings.whole` is one view
that draws everything itself, as the inline HUD and the face do. `NotchContext`
carries the view model, the album art namespace shared with Home, the gesture progress
and the hover state.

The list of requests is shared by all screens. Each screen computes its own layout,
because one may be in full screen or open while another is not. The controller
keeps one timer for the next change, and none when nothing is due.

When the displays change, the app closes its windows and creates new ones inside
`changeScreens`. The slot sees only the result, so what is showing stays and its time
runs on. A lock and the app's end detach directly, and leave no screen at once.

Two rules for sources:

- Each `id` has one registered content. Register it before posting: a request without
  content still wins its place and draws an empty notch.
- An alert whose time must not start again after the notch was opened and closed needs
  a header view. Without one, the open notch covers it. This applies to 4b's task
  alerts.

## Who owns what

- **Sources** own their data and timing: when a prayer is due, whether a radio is
  playing. `AdhanController` keeps its own queue and posts the current alert only.
- **The arbiter** owns what is visible.
- **Audio** stays with `AdhanController`: it pauses what is playing and resumes it.
  Today it knows only `MusicManager`. Phase 3 makes the radio pausable there; it
  does not detect the adhan through the arbiter. No other alert pauses sound, and
  no alert plays a sound while an adhan is sounding.

## What each phase posts

| Phase | Request |
|---|---|
| 2, existing | Dhikr: `reminder`, row, 8 s, `skip`, `neverInFullScreen` |
| 3 | Radio: `nowPlaying`, wings, until withdrawn, `wait`. A verse line may use the row at the same level |
| 4 | Task start: `timely`, 30 s, waits until the task ends. Focus finished: `timely`, 30 s, waits 10 minutes. Running timer: `timer`, until withdrawn |
| 5 | AirDrop sent: `system`, 3 s, `skip`. Low battery: `system`, 3 s, waits 1 minute. Link cleaned: `notice`, 3 s, `skip`. Keep awake ended: `notice`, 3 s, waits 1 minute. Keep awake is on: `status`, until withdrawn, `wait`. All use the wings |
| 6 | Companion: `companion`, wings, until withdrawn. Island styles wrap the arbiter's view |
| 7 | Headphones and charging: `system`, 3 s, `skip`. Supplies `allowedWhileLocked` |

A phase that needs something this table cannot express asks for a change here
instead of adding a branch to `ContentView`.

## Reduce Motion

All slot changes go through one place, so 4a also honors the system setting there:
the closed notch fades instead of stretching, opening and closing do not bounce,
and moving titles stand still. Later phases read the same helper.

## Done when

- A table test in `SakinaKit` runs every combination of battery, HUD (inline or
  not), adhan, music, title line, face, hidden, full screen and open through a copy
  of today's chain and through the arbiter, and both choose the same content.
- The off-screen harness renders each state before and after, and the visible width
  matches, except where a difference below says otherwise.
- The intended differences are listed here, each with a reason. The test covers those
  about content and hover. The equal sides and the strip's width are checked by
  pictures, not by the test:
  - With power notices off, plugging in hides the music for three seconds today. It
    will stay.
  - The song title line is hidden under a power notice.
  - The power notice gets equal sides, so it is centered on the camera.
  - Hover is blocked only by what is visible. Today a title hidden in full screen, or
    an adhan covered by a power notice for three seconds, blocks it too.
  - The invisible strip that catches the pointer below a short notch follows the
    visible width. Today it is wider or narrower for power, inline HUD and title.
- Tests cover: adhan over a task alert and back, a task that ended while waiting,
  two players, a skipped dhikr, two screens in different states, a volume
  bar that is posted again, sleep during an alert, and a locked screen where an
  activity off the list outranks one on it.
- `ContentView` has no branch for a specific activity.
- With nothing posted, the arbiter has no timer.

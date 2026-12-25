# Sakina phase 4: the notch slot and the day

Date: 2026-12-24. Status: approved by the user on 2026-12-24.
Parent design: `2026-12-22-sakina-design.md`. Mockup:
`../mockups/2026-12-24-phase4-day.html`. The closed notch has its own spec, which
other phases cite: `2026-12-24-sakina-notch-slot-design.md`.

## Intent and why

Phases 1 and 2 cover prayer and worship. Phase 4 adds the rest of the day: tasks
with a time, focus, habits, and one page that shows the whole day and the days
before it. It covers NotchAR features 4, 5, 6, 9, 10, 19 and 20 in Arabic and
English. It also gives every phase one way to use the closed notch.

## Goals

- Marking a task or a habit takes one click once its page is open.
- A task's start and the end of a timer are noticed without covering any work.
- A running timer stays visible while music plays.
- Nothing recorded is lost by quitting, sleep or an update.

## Non-goals

- Repeating tasks, tasks without a time, subtasks, tags.
- Writing to or reading from Calendar and Reminders. Upstream already shows them.
- Sync, accounts, network requests, macOS notifications.
- Turning on the system's Focus mode or blocking apps.
- Habits with amounts, or only on some weekdays.

## Anti-goals

- Blame. No "missed", no red, and no percentage, streak or score for prayers.
  Streaks are for habits only.
- A notch that takes the keyboard, or opens by itself.
- An alert sound during the adhan.
- A streak broken because the last habit was marked at 00:30.

## Approaches

**Where the pages live.** (1) One Today tab with side icons, like Prayer: **the
user's choice**; it leaves tab places for later phases. (2) Inside Home: no new
tab, but crowds the song and calendar. (3) A tab each: fastest, but no room left.

**Task alert.** (1) A line below the camera: **the user's choice**; the full name
fits and work stays visible. (2) Beside the camera only: long names are cut.
(3) Opening the whole notch: clear, but covers 640 × 190 of the screen.

**Song and timer together.** (1) They share the wings: **the user's choice**.
(2) The song wins, as the parent spec said: the timer disappears. (3) The timer wins.

**The day.** (1) Fajr to Fajr for habits and focus, as for worship: **the user's
choice**. (2) Midnight: history would mix two kinds of day.

**Storage.** (1) A new file, `Planner.store`, beside `Worship.store`: **our call**.
A fault in one cannot touch the other, and phase 2's records need no change.
(2) New tables in the worship file: one file, but a real risk to existing marks
for no gain, since history only reads them.

## Our calls (please correct)

- Every task has a date, a start and a length. No repeating tasks: habits cover those.
- Habits are daily, and either done or not.
- The entry window takes the keyboard, because typing is the point of opening it.
- Pomodoro and stopwatch pause while the Mac sleeps; a timer follows the clock.
- Sound is on when time is up and off for a task start.
- Task names stay off the lock screen. Timers do too, until phase 7 adds them.
- Tasks, focus and habits live in their own file. The worship schema stays at
  version 1, so the real migrations tested here are the planner's.
- No app-side test target.
- The arbiter keeps a list of requests and computes the winner (approach 1 in its
  spec).

## Parts

Each part is its own PR and leaves a working app.

| Part | Contents | NotchAR |
|---|---|---|
| 4a | Notch slot arbiter, Reduce Motion. Looks the same apart from the small differences listed in its spec | none |
| 4b | Today tab, tasks, start alert, `Planner.store`, shared observe helper | 4, 5 |
| 4c | Focus, timer in the closed notch, daily goal | 10 |
| 4d | Habits, week, streaks, 30 days | 9, 20 |
| 4e | Overview and history | 6, 19 |

4b, 4c and 4d need 4a; 4e needs all of them. Until 4e, the tab opens on Tasks, and
the side icons show only pages that exist. 4a is merged before phase 3's
code, because the radio needs it.

## Which day

- Habits, focus and the overview use phase 2's day, from Fajr to Fajr, through
  `WorshipClock`. With no location the day changes at midnight.
- A task keeps the date and time it was given. 11:00 stays 11:00 after a change of
  time zone. The Tasks page moves to the new date at midnight.
- A focus session belongs to the day it started in.

## The pages

**Overview.** Date, Hijri date and clock (phase 6 may put its clock card there). The current task with its remaining time,
or the next one today. The next prayer with a countdown. Habits as colored circles
that can be clicked. Focus against the goal. What is playing now. Clicking a card
opens its page; the prayer card opens the Prayer tab. Between midnight and Fajr it
stays on the ending day, while the task card follows the real time. A missing piece
(no city, nothing playing, no habits) leaves one quiet line, not an empty card.

**History.** The back arrow shows earlier days, as far as the first record.
Worship lists what was marked: prayers, sunnah, extra worship, Quran pages,
tasbeeh. Tasks show done and not done in the same neutral style. Then focus time
and habits. It is read-only, and "Today" returns.

**Tasks.** One day's tasks by start time, with arrows to other days, including
future ones. A task whose time is now glows green and shows what is left; two
overlapping tasks both glow. A click on the circle marks it done; a done task stops
glowing. "New task" and clicking a name open the entry window.

**Entry window.** A small window under the notch with name, day, start time and
length (30, 60, 90 minutes, or an end time). It takes the keyboard, because the
user clicked to type. Return saves, Escape closes, and it stays when the notch
closes. It also edits and deletes. A task may end after midnight but lasts less than
24 hours. A global shortcut can open it; none is set by default.

**Focus.** Three modes, one session at a time:
- *Pomodoro:* 25 minutes of focus and a 5 minute break, with 15 minutes after the
  fourth. A break starts by itself; the next focus waits for a click.
- *Timer:* 5, 10, 15, 25, 45 or 60 minutes, or any length up to 3 hours.
- *Stopwatch:* counts up until ended.

Beside it, today's focus against the goal (2 hours by default) and the last seven
days as bars. Focus phases, timers and the stopwatch count; breaks and pauses do
not. Time asleep or with the app closed never counts. Sessions under one minute are
not kept. Reaching the goal is shown on the bar,
with no alert.

**Habits.** A row per habit: color, name, last seven days, streak. A click on any
of the seven cells marks or clears that day, so a forgotten evening can be fixed.
More than four scroll. A click on the name shows the current streak, the longest
streak, and the last 30 days. Habits are done or not done, every day.
- A streak is the run of marked days up to today, or up to yesterday while today is
  still open.
- Days before a habit was added are blank and never break a streak. They can still
  be marked if they are among the seven cells.

**Settings → Today.** Task alert and its sound; focus, break and long-break
lengths; sound when time is up; daily goal; habits (add, rename, color, reorder,
remove); the entry window's shortcut. Removing a habit hides it from today on and
keeps past days.

## Alerts

- **Task start:** wings with the time, and a line with the name, "Start focus" and
  "OK", for 30 seconds. It waits behind an adhan until the task's own end. When the
  notch is open it shows in the header, like the adhan.
- "Start focus" starts a Pomodoro named after the task. If a session is running or
  paused, only "OK" is shown.
- Two tasks starting together show one after the other. A task marked done, deleted,
  or added after its start time gives no alert.
- After sleep, a task that is still running is announced with its original time; one
  that has ended is not.
- **Time is up:** same form, for 30 seconds, waiting at most 10 minutes. The end of a
  break offers "Start focus".
- **Sound:** short and soft. On for "time is up", off for tasks. Never during an
  adhan, and never pauses music.
- No alert has a timer running for it when its setting is off.

## The timer in the closed notch

- A running session, breaks included, shows its time beside the camera, and shares
  the wings with a song or radio.
- A paused one shows its time dimmed, only when nothing is playing.
- A Pomodoro waiting for a click to start the next focus shows nothing.

## Focus through sleep and quitting

- Pomodoro and stopwatch pause when the Mac sleeps or the app quits, and wait for a
  click to continue.
- A timer follows the clock through both, and reports on wake if it ended in the
  last 10 minutes.
- After a crash, at most the last minute is lost.
- The countdown redraws once a second only while visible.

## Storage and migration

- `Planner.store` is SwiftData in the app's folder, with its own versioned schema.
  4b adds tasks, 4c focus sessions, 4d habits and their days: three schema versions,
  so the user's own data goes through two real migrations before 1.0.
- Opening, the newer-version guard, and "marks are not being saved" move out of
  `WorshipStore` into one shared piece that both stores use.
- **Migration test:** a store file written by each merged version is kept as a test
  fixture. A test opens each with the current code, checks every value, writes, and
  opens it again. This includes a `Worship.store` from the merged phase 2, so a
  later change to that schema cannot lose marks unnoticed.

## Items deferred from phase 2

| Item | Decision |
|---|---|
| Reduce Motion | In 4a, for the notch itself. Each later part covers its own views. Upstream's settings and onboarding wait for 1.0 |
| Shared observe helper | In 4b, which would otherwise add a fourth copy. Covers notifications and the location change, and replaces the existing copies |
| Real migration test | In 4b, extended in 4c and 4d, as above |
| App-side test target | **Not added.** Hosted tests launch the app, which shows a second notch on the user's screen, and need signing on CI. Instead the rules, and the services that decide which day a click belongs to, live in `SakinaKit` with the clock and settings passed in. Views are checked with the off-screen harness |

## How it is built

- Rules and storage go in `SakinaKit`: task schedule and alert times, focus session,
  streaks, day overview, `PlannerStore`.
- Views go in `boringNotch/Sakina/Day/`, the slot in `boringNotch/Sakina/Notch/`.
- Upstream edits: `ContentView` and the coordinator in 4a; one tab entry, one case in
  `NotchViews`, and one Settings section in 4b.
- Colors, digits and times come from the existing prayer values and `PrayerTimeText`.
  In Arabic no middle dot goes beside a digit, where it reads as a zero.

## Done when

- Every page matches the mockup in Arabic and English, right to left included.
- The arbiter's own list is done (see its spec).
- A task alert during an adhan appears after it, and the song returns after both.
- A habit marked at 00:30 counts for the day that is ending, and its streak holds.
- Marks and focus time survive quitting, sleep, a crash and an update.
- With no task left today, no running session and the reminder off, phase 4 adds no
  timer beyond one for the next change of day.

## Left to the builder

Type names, view structure, animations, exact alert sounds (system sounds only),
the eight habit colors, and the wording of empty states.

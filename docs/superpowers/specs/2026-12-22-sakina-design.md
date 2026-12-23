# Sakina (سكينة) — notch app design

Date: 2026-12-22

## Intent and why

Build a free, open-source macOS notch app that competes with NotchAR
(https://amar-yaser-portfolio.vercel.app/notchar), a paid (199 EGP / $5)
Arabic-first notch app. NotchAR combines notch UI (music, AirDrop) with an
Islamic and productivity day-companion (prayer, Quran radio, adhkar, tasks,
habits, focus).

We win on **polish and trust**, not on a different concept:
- free, with source on GitHub;
- signed and notarized: opens on first launch with no Gatekeeper warning
  (NotchAR's activation is manual via WhatsApp; Boring Notch needs `xattr`);
- automatic updates;
- full Arabic (RTL) and English;
- every NotchAR feature, done more smoothly.

## Goals

- Feature parity with all 22 NotchAR features in the first public release.
- Signed with a Developer ID, notarized, distributed as a DMG plus Homebrew
  cask, with in-app auto-update.
- Arabic and English UI, correct RTL layout, Hijri date, Arabic numerals
  option.
- No account, no sign-up, no server of our own: all user data local.

## Non-goals

- Paid tiers, licensing, accounts, activation flows.
- A sales/landing page (later, separate project).
- Mac App Store distribution (sandbox blocks the notch/private APIs).
- Non-notched Macs as a first-class target (should still run, via the
  existing Boring Notch fallback, but not tuned).

## Anti-goals (failure even if it "works")

- Any Gatekeeper warning or Terminal step to open the app.
- Noticeable CPU/battery drain at idle (the notch is always on screen).
- Reusing NotchAR's name, icon, screenshots, copy or visual identity.
- Wrong prayer times or a missed adhan.
- Broken RTL (mirrored icons, misaligned numbers, clipped Arabic text).

## Constraints

- **Base:** fork of `TheBoredTeam/boring.notch` (GPL-3.0, Swift/SwiftUI,
  macOS 14+, ~11.6k stars, actively maintained). Our app is therefore
  GPL-3.0 and its full source is public. Keep upstream's license file and
  `THIRD_PARTY_LICENSES.md`, and credit Boring Notch in About.
- Must be renamed and re-branded (own name, icon, bundle ID); upstream's
  name and logo are not ours to ship.
- Distribution outside the App Store, no sandbox (as upstream).
- Apple Developer Program account ($99/yr) — the user will get one.
- Build: Xcode 26, macOS 15.6+ for development; runtime macOS 14+.

## Approaches considered

1. **Fork Boring Notch (chosen).** Notch window, sizing per display,
   music/Now Playing (MediaRemoteAdapter, macOS 15.4+), calendar,
   reminders, camera mirror, battery, file shelf + AirDrop, HUD
   replacement already exist and work. Trade-off: GPL forces open source —
   acceptable because the app is free, and public source supports the trust
   goal. We inherit upstream's architecture and must keep merging upstream.
2. **From scratch, closed source.** Full control and no inherited code, but
   months more work to reach what upstream already does, for a free app
   that gains nothing from being closed.
3. **From scratch, studying open projects.** Same cost as 2; only useful
   if the code had to stay closed.

The user chose 1 after learning the app will be free.

## What exists in upstream vs. what we add

Already in Boring Notch: Now Playing + controls + visualizer, calendar,
reminders, camera mirror, battery/charging, shelf with drag-drop and
AirDrop, volume/brightness/backlight HUD, gestures, notch sizing,
localization via `Localizable.xcstrings` (Crowdin), Sparkle-style updates
(verify).

To add, mapped to NotchAR's 22 features:

| # | Feature | Notes / suggested source |
|---|---|---|
| 1 | Quran radio (Cairo, Makkah, Kuwait, Jordan, Algeria + more) | Live stream URLs; mp3quran.net radio API for reciters. Play via AVPlayer, show in the music slot |
| 2 | YouTube in the notch, resizable | WKWebView with the embed player in an expandable, edge-resizable panel |
| 3 | Island styles: black, white, glass | Theme setting on the notch container; glass = `NSVisualEffectView` / material |
| 4 | Timed tasks; current task glows | Local store; start/end time; "now" state highlighted |
| 5 | Task start alert | Notch expands and shows the task at its start time |
| 6 | Whole day at a glance | A "Today" tab: now playing, clock, next prayer, habits, current task |
| 7 | Prayer & worship | Prayer times by city/location (Adhan Swift library, MIT, offline calc + method per country), Duha, mark fard/sunnah, Quran wird, adhkar |
| 8 | Lyrics / verses alongside playback | Synced lyrics from LRCLIB for songs; verse text for Quran recitation where timing data exists |
| 9 | Habits with colors + weekly chart | Swift Charts |
| 10 | Focus: Pomodoro, timer, stopwatch, daily goal | |
| 11 | Tasbeeh, keep-awake, one-tap shortcuts | Keep-awake via `IOPMAssertion`; shortcuts run Shortcuts.app / apps |
| 12 | 11 clock styles, Hijri date | `Calendar(identifier: .islamicUmmAlQura)` |
| 13 | Works on lock screen | Song, radio, timer, headphones, charging. Needs research — likely private SkyLight window level; isolate behind a flag |
| 14 | Selective alerts: adhan, AirDrop, battery, cleaned links | Per-alert toggles |
| 15 | Periodic dhikr / salawat reminder | Interval setting |
| 16 | Files + AirDrop | Upstream shelf (exists) |
| 17 | Clipboard history; strip tracking params | Poll `NSPasteboard.changeCount`; strip `utm_*`, `fbclid`, `gclid`, `si`, etc. |
| 18 | System monitor: CPU, RAM, network, battery | `host_statistics`, `getifaddrs`, IOKit |
| 19 | Daily history: prayers, worship, tasks, focus | Local store, per-day view |
| 20 | Habit streaks + 30-day chart | |
| 21 | Custom adhkar with counts; extra worship marks | |
| 22 | Companion: icon, color, animation, visibility | Small animated mascot in the closed notch |

"Better than NotchAR" items on top of parity: signed/notarized,
auto-update, bilingual, no account, Homebrew cask, adhan audio choice per
prayer, offline prayer times.

## Decided

- Fork Boring Notch; GPL-3.0; public GitHub repo.
- Free. No accounts, payments or activation.
- Signed with Developer ID and notarized.
- First public release = full parity with all 22 features.
- Edge = polish and trust.
- Name: **Sakina / سكينة**. Bundle ID fixed before the first build and
  never changed (format `<reverse-domain-of-owner>.sakina`).
- Parity is the target, not a hard gate: a feature that proves unreliable
  (e.g. lock-screen display) may ship in a later update.
- No deadline: ship when polished.

## My calls (correctable)

- Persistence: SwiftData for tasks, habits, history, adhkar, clipboard.
- Prayer times computed locally (Adhan library), not from a web API, so
  they work offline; default method chosen from the user's country.
- Location: Core Location with manual city fallback.
- Arabic is a first-class locale; English stays default for non-Arabic
  systems.
- Lock-screen display (#13) is the riskiest feature: spike it first; if it
  needs private APIs that are unstable, ship it behind a setting.
- Keep the fork mergeable with upstream: put new features in our own
  folders/modules and touch upstream files only at integration points.
- CI: GitHub Actions builds, signs, notarizes, and publishes the DMG and
  appcast on tag.

- Parity reference: the NotchAR page's 22 feature captions are the
  acceptance list; each feature is "done" when it does what its caption
  says, in Arabic and English, RTL-correct.
- Adhan: plays when the Mac is awake and the app is running, regardless of
  Focus (with a setting to respect Focus). If the Mac slept through a
  prayer, show a late notice on wake. No privileged helper to wake the Mac.
- Prayer-time accuracy: validate against official timetables for Egypt,
  Saudi Arabia, Kuwait, Jordan, Algeria and Turkey (Diyanet) within
  ±1 minute; add per-prayer manual offsets.
- Religious content: Quran text from Tanzil (attribution kept), adhkar
  from Hisn al-Muslim, adhan recordings only where redistribution is
  allowed. The user reviews the religious content before release.
- Visual design: done by us (Claude) with mockups for the user to approve
  before building each surface: closed notch, open notch tabs, clock
  styles, companion.
- Closed-notch priority, highest first: system alerts (AirDrop, battery)
  → adhan → task start → now playing / radio → running timer →
  companion. Adhan pauses music or radio and resumes it after.

## Left to the builder

- Module layout, data models, view hierarchy.
- Exact stream URLs and API choices, checking each one's terms.
- Ordering of work within the release (suggest: rebrand + signing/CI
  first, then the prayer/Quran core, then productivity, then the rest).
- Performance budget and how to measure it.

## Open (theirs)

- GitHub account/org for the repo (this also fixes the bundle ID prefix).
- Icon: designed by us, approved by the user.

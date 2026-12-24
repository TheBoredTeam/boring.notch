# Sakina phase 2: worship

Date: 2026-12-24. Status: approved by the user on 2026-12-24.
Parent design: `2026-12-22-sakina-design.md`. Mockup: `../mockups/2026-12-24-phase2-worship.html`.

## Intent and why

Phase 1 tells people when to pray. Phase 2 helps them keep the rest of the
day: mark prayers, sunnah and Quran pages, read adhkar with a count, use a
tasbeeh, and get a quiet dhikr reminder. It covers NotchAR features 7, 11
(tasbeeh only), 15 and 21, in Arabic and English.

## Goals

- Marking a prayer or counting a dhikr takes one click once the page is open.
- Every religious text has a source, and the user reviews it before release.
- The day's record is stored, so phase 4 can build history and streaks on it.

## Non-goals

- Reading the Quran in the notch, and recitation (phase 3).
- History pages, streaks and charts (phase 4).
- Keep-awake and one-tap shortcuts (phase 5), the companion (phase 6).
- Sync between devices, and any network request.

## Anti-goals

- A wrong word, count or source in a dhikr.
- Scoring or blaming people for what they did not mark. Unmarked stays neutral.
- A reminder that makes sound, pauses music, or covers the adhan.
- Lost marks after a restart or an update.

## Approaches

1. **Inside the Prayer tab, with four side icons (the user's choice).** Keeps
   the few tab places free for later phases. Reaching adhkar takes one more
   click the first time; the tab remembers the last page.
2. **A separate Worship tab.** Clearer name, but uses a tab place.
3. **One tab per feature.** Rejected: there is no room beside the camera.

## The pages

**Times.** The phase 1 page with a check on Fajr, Dhuhr, Asr, Maghrib and
Isha. The check appears once the prayer's time has come. Click to mark, click
again to clear. Sunrise has no check. From midnight until Fajr the page keeps
showing the day that is ending, so Isha can still be marked; "next prayer" is
the coming Fajr. (Phase 1 switches the row at midnight; this changes it.)
With no location the page asks for a city as it does now, and the other three
pages still work.

**My day.** Chips for the regular sunnah prayers (2 before Fajr, 4 before
Dhuhr, 2 after Dhuhr, 2 after Maghrib, 2 after Isha), Duha, Witr, and any
worship the user adds. Below them the Quran pages: today's count against the
daily target, the current page of 604 with its surah, and − / +. "+" adds a
page to both today's count and the current page. "−" undoes one of today's
pages and is disabled at 0. The current page is set in Settings, which does
not change today's count.

**Adhkar.** Sets: morning, evening, after prayer, and "My adhkar". One dhikr
at a time with its source and a count ring. A click counts; a full count moves
on after a short pause. Back and forward buttons. Long texts scroll. Progress
in a set is kept for the day. The after-prayer set starts again when the next
prayer's time comes.

**Tasbeeh.** One phrase, a count ring and the day's total. A click counts.
There is no keyboard counting: the notch opens on hover and never takes the
keyboard, so it cannot swallow what someone is typing. The user picks the
phrase and a target of 33, 100 or none. Reset clears the ring, not the day's
total.

**Reminder.** A short dhikr drops below the camera for 8 seconds, with no
sound and no effect on music. Off until turned on. Every 15, 30, 60 or 120
minutes, between two chosen hours. Skipped, not queued, while an adhan alert
shows, while the notch is open, while an app is full screen, and while the Mac
is asleep or locked.

**Settings → Worship.** Reminder, daily Quran pages, current page, sunnah chips
on or off, extra worship (add, rename, remove), and My adhkar (text and count;
add, edit, remove, reorder).

## Our calls (please correct)

- **The day runs from Fajr to Fajr.** Isha, Witr and night adhkar at 00:30
  belong to the day before. With no location set, the day changes at midnight.
- **Which set opens:** morning from Fajr until Asr, evening from Asr until the
  next Fajr. With no location, evening starts at 15:00.
- **Default target:** 4 Quran pages a day. After page 604 the count returns to
  page 1.
- **Texts are Arabic in both languages of the app.** Menus, sources and
  buttons are translated. The English translations we found come from sites
  whose reuse terms are not stated, so they wait until there is permission.
- **Removing** an extra worship or a custom dhikr hides it from today on and
  keeps past days.

## Content and licenses

- **Adhkar:** `asellam/HisnElMuslim`, MIT, commit `872764c`. The whole of Hisn
  al-Muslim, typed from the printed book and compared with a second copy by its
  author. Every entry has a count and a source. We use three chapters: morning
  (24), evening (22) and after prayer (8). Bundled as a file, never downloaded.
- **Second check:** compared with `Seen-Arabic/Morning-And-Evening-Adhkar-DB`
  (MIT, commit `39d422f`), ignoring vowel marks and punctuation. All but a few
  morning and evening entries match letter for letter; every difference goes on
  the review page.
- **Combined entries:** the book prints some steps as one entry, such as the
  three surahs, or 33 + 33 + 33 after prayer. We split those into steps with
  their own counts, and mark each split on the review page.
- **Quran passages inside the adhkar:** Ayat al-Kursi and the last three surahs
  are Tanzil's Simple text, in the spelling the system Arabic font draws
  correctly. Kept unchanged, with attribution and a link. "Hasbi Allah", the end
  of 9:129, keeps the book's spelling.
- **Review:** one page listing every text, count and source, for the user to
  approve. Nothing is released before that approval.

## How it is built

- `SakinaKit` gets the rules, with tests: the Fajr-to-Fajr day, which marks are
  open, adhkar session and counting, tasbeeh, Quran pages, and reminder times.
- The app side goes in `boringNotch/Sakina/Worship/`. Edits to upstream files
  stay at integration points.
- Daily records use SwiftData in the app's own folder. Settings stay in
  Defaults.
- The reminder is a new row below the closed notch, with lower priority than
  the adhan and system alerts.

## Done when

- Every page matches the mockup in Arabic and English, right to left included.
- Marks and counts survive quitting, sleep and an app update.
- At 00:30 a mark lands on the previous day; after Fajr a new day starts empty.
- A test compares the bundled Quran passages with Tanzil's text, letter by
  letter.
- With the reminder off there is no timer running for it.

## Left to the builder

Type names, view structure, animations, and the exact list of reminder phrases
(from the reviewed texts only).

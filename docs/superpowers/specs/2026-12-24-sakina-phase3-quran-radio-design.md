# Sakina phase 3: Quran radio, verses and lyrics

Date: 2026-12-24. Status: approved by the user on 2026-12-24. Four points were
made exact while planning: repeated verses, the timing release, bare surah names in
song titles, and the closed notch on 4a.
Parent design: `2026-12-22-sakina-design.md`. Mockup: `../mockups/2026-12-24-phase3-quran-radio.html`.

## Intent and why

Listen to the Quran from the notch, and read along when the position in the
recitation is known. Covers NotchAR features 1 (Quran radio) and 8 (verses and
lyrics that follow what is playing), in Arabic and English.

## Goals

- One click starts a station. The radio behaves like music everywhere in the app.
- The verse on screen is the verse being recited, or there is no verse.
- Every Quran letter shown comes from Tanzil.
- Lyrics follow the song and match the right recording.

## Non-goals

- Verses on live radio: no broadcaster sends the position.
- Word by word highlighting, translations, tafsir, search, reading mode.
- Recitations other than Hafs with verses, downloads, offline listening, recording.
- Lock screen (phase 7), history of listening (phase 4), YouTube (phase 6).

## Anti-goals

- A wrong verse on screen, or Quran text typed by users of a lyrics site.
- Radio playing over the adhan or over the user's music.
- A station under a name we did not confirm.
- Any new timer or connection while nothing plays.

## Approaches

1. **Radio, plus surahs Sakina plays with verses in sync (the user's choice).**
   Also shows verses for matching recordings in Spotify and Music. More work,
   but the position is exact for the surahs we play.
2. **Radio and Spotify/Music only.** Smaller, but verses depend on the release.
3. **Radio and lyrics only.** No verses.

Recognising verses by listening to the radio was rejected: a wrong guess shows
a wrong verse.

## The surfaces

**Quran page.** A fifth icon in the Prayer tab, with two parts.

- *Radio:* a scrolling grid. Click plays, click again stops. National stations
  first, then reciters. A station that opens its official page has a slanted
  arrow. While connecting the tile shows progress; if it fails, the tile says
  so and a click tries again.
- *Surahs:* a reciter, a surah and a play button. The last choice is kept.
  While a surah plays, the page shows the verse, surah name, verse number,
  reciter, position, previous verse, pause and next verse. A close button
  returns to the choice without stopping. The surah stops at its end.

**The verse.** The whole verse in phase 2's Quran font. A verse too long for
the page scrolls with the time left in it; scrolling by hand stops that until
the next verse. The basmalah before a surah shows as its own line. During the
isti'adha and before the first verse the page shows the surah's name. In a
pause between verses the last verse stays.

**Home.** Radio and surahs use the current music slot, with our own artwork.
Live radio has a stop button and no time bar; next and previous change the
station. A surah has pause and a time bar; next and previous change the verse,
and the verse shows under the name. Shuffle, repeat and favourite are off. The
artwork opens the Quran page.

**Closed notch.** The current music view, unchanged.

**Spotify and Music.** The line under the artist shows the verse, the lyrics or
nothing, by the rules below. A verse takes up to two lines and a longer one
scrolls with its time; it is never cut short. Synced lyrics show the current
line and the next one dimmed.

**Settings → Quran and lyrics.** Verses with recitation (on), song lyrics (off,
upstream's existing key, moved here from Media), default reciter, credits.

## Playback rules

- Starting radio or a surah pauses the user's music. It does not restart later.
- **Who has the slot:** Sakina's audio takes it when started and keeps it while
  paused or stopped, so play brings it back. It gives it up when music starts in
  another app, when a surah ends, and at quit. The surah's place is remembered.
- If music starts in another app, Sakina's audio pauses. "Another app" means what
  the user's chosen music source reports: with Now Playing, the default, that is
  any app, a browser video included; with Spotify it is Spotify only.
- Stopping live radio disconnects; play joins the live broadcast again. A surah
  continues where it stopped.
- The adhan pauses either one and brings it back after. A station that is still
  connecting counts as playing. A station the user stops during the adhan stays
  stopped. One chosen during the adhan waits and starts when it ends.
- Sleep pauses. Waking does not start sound by itself.
- Media keys control Sakina's audio while it is the one playing.
- A lost connection is tried three times over about 30 seconds, then the page
  says the station is not answering.
- Nothing starts at launch.

## Stations

| Station | In Sakina | Source |
|---|---|---|
| Cairo | plays | `stream.radiojar.com/8s5u5tpdtwzuv` |
| Jordan | plays | `jrtv-live.ercdn.net/jrradio/quranradiovideo.m3u8` |
| Algeria | plays | `webradio1.tda.dz:8001/Coran_64K.mp3` |
| Sharjah | plays | `live.kwikmotion.com/smcquranlive/quranradiolive/playlist.m3u8` |
| Qatar | plays | `live.kwikmotion.com/qmcquranradiolive/quranradio/playlist.m3u8` |
| Saudi Arabia | opens its official page | SBA terms ask for written consent |
| Kuwait | opens its official page | `51.com.kw/radio-live/371`; no stream found |
| Reciters | play | mp3quran.net stations |

- The five national streams and one reciter station loaded in AVFoundation on
  24 December 2026, without playing sound. The other reciter stations are untested.
- We found no published terms for the five that play. **The user accepted this
  on 24 December 2026.** We link straight to the stream, name the station, and
  never record or relay it. A station that objects is removed in an update.
- Cairo's address was not found on the broadcaster's own pages.
  Cairo's audio partly matched the official feed (0.63). The user confirms each
  station by ear in the trial; one that is not confirmed is left out.
- Cairo's address redirects to plain http. The app already allows this. Store
  the address in the table, never the redirected one.
- mp3quran.net's policy: "we allow any visitor or developer to copy any material
  or use any link on the websites", which names qurango.net too.
- From its list we take only Hafs reciters. No fatwa, tafsir, hadith, ruqyah or
  translation stations.
- The list is a file in the app. A changed address needs an app update.

## Verses

- **Text:** the whole Tanzil Simple text, version 1.1, bundled unchanged with its
  notice, attribution and link (CC BY 3.0). Phase 2 used the same file; SHA-256
  `f3268cfe7a400add8a8024fe23368d66f58cc8baa51773fe94e323625c66344b`.
- **Basmalah:** Tanzil puts it at the start of verse 1 in every surah but 1 and 9.
  We split the line on screen when the timing has it apart, and keep the letters.
  Surahs 95 and 97 write it with one extra mark, so split by its four words, not
  by comparing the string.
- **Audio and times:** mp3quran.net v4, Hafs recitations with all 114 surahs, in
  the reciter's own `code`. Only verse numbers and times are used, never its text.
  Verse 0 is the basmalah, -1 the isti'adha.
- **Bundled:** a tool in `tools/` takes the times and lengths from mp3quran.net's
  fixed timing release `2026.12.97` and writes them into the app. What the user
  reviewed is what ships, and matching a Spotify track sends nothing to
  mp3quran.net. Only the audio is streamed.
- **Checks before showing anything:** every verse of the surah is there, in
  order, with times that rise and fit the recording. The same verse may come again
  right after itself, because reciters repeat verses. Any other jump fails the
  surah. The tool checks this, and the
  app compares the length of the audio it opened with the file, within 1 second.
  If either fails, the surah plays without verses.
- **Variable-bitrate files** play without verses: after a seek the player's clock can
  be seconds off. So do files whose length is not the release's. The tool finds both.
- The page says that times are automatic and can be wrong, as the source asks.
- **Reciters:** about 25 well-known ones, listed on the review page.

## What plays in Spotify and Music

1. **Is it a recitation?** The title or album says surah or Quran, or the artist
   is a known reciter, in Arabic or Latin letters. A bare surah name is not enough:
   Maryam and al-Qamar are song titles too. Rule 3's comparison covers the rest.
2. **If yes:** show verses only when reciter and surah are known and the length is
   within 1 second of that reciter's recording. Otherwise show nothing. LRCLIB and
   Music's own lyrics are not used.
3. **If no, and lyrics are on:** ask LRCLIB with title, artist, album and length,
   and accept only a length within 2 seconds. Before showing, compare with the
   Quran text without marks: if a line of four words or more is from the Quran,
   show nothing. This holds for Music's own lyrics too.

Upstream today takes LRCLIB's first result, whatever its length, and LRCLIB does
hold Quran text typed by users.

In Apple's catalogue, tested on 24 December 2026 with 7 reciters and 4 surahs,
some releases by al-Husary, al-Minshawi and al-Muaiqly match and as-Sudais does
not. Spotify was not tested; the trial covers it. Equal length is strong evidence
of the same recording, not proof, so the switch in Settings turns this off.

**LRCLIB rules:** a User-Agent with the app's name, version and repository;
`Retry-After` is respected; one request at a time; results are cached for the
session. Settings says that title, artist, album and length leave the Mac. Lyrics
are never bundled or exported. LRCLIB publishes no license for the lyrics, so
they stay off until the user turns them on.

## How it is built

- `SakinaKit` gets the rules, with tests: stations, Quran text, verse timing and
  its checks, recitation matching, the Quran text guard, LRC reading.
- The app side goes in `boringNotch/Sakina/Quran/`: one player for radio and
  surahs, and its page.
- The player is a media controller, like upstream's Spotify and Music ones.
  `MusicManager` uses it while Sakina's audio is loaded and returns to the user's
  controller after. The closed notch then works as it is.
- What has to change in existing code: the playback state gets "live" and
  "connecting"; Home hides the time bar for live radio and opens the Quran page
  from the artwork; station and surah names never go to the lyrics search; the
  user's controller stays connected beside ours, to notice other music starting,
  and reports about Sakina itself are ignored; the adhan session learns about a
  connecting station and about one stopped while it was already paused.
- Verse changes are scheduled for the next verse's time, not polled.
- **Helper process:** `mediaremote-adapter.pl` must end when Sakina quits, and
  within seconds after a crash or force quit.

## The closed notch, on the phase 4a arbiter

This phase starts after 4a (`2026-12-24-sakina-notch-slot-design.md`) is merged.

- Radio and surahs reach the closed notch through `MusicManager`, so 4a's own music
  request shows them: `nowPlaying`, wings, `wait`, inactive when paused. Radio posts
  no second request. That is what "one entry for music and radio" means.
- The shared wings with a running timer, the lock screen list and the hidden
  notch then work for radio with no extra work.
- A station that is connecting counts as active.
- No verse in the closed notch, so the row is not used.
- The arbiter handles no sound. The adhan pauses radio through `MusicManager`.

## Done when

- Every surface matches the mockup in Arabic and English, right to left included.
- A test finds the bundled text identical to Tanzil's file: hash, 6,236 verses.
- The review page lists the Tanzil edition and hash, the count of verses in each
  surah, the basmalah rule, every reciter and every station, and the user approves
  it before any release.
- Times of every offered reciter pass the checks for all 114 surahs, or that surah
  is marked as playing without verses.
- An adhan during radio, a surah and Spotify pauses each and brings each back.
- A Quran track with a text on LRCLIB shows Tanzil's verse or nothing.
- With nothing playing, the new code has no connection and no timer; after
  quitting there is no helper process.

## Our calls (please correct)

- The Quran page is a fifth icon in the Prayer tab, as in phase 2, not a new tab.
- The user's music does not restart after radio is stopped.
- A surah stops at its end; it does not go on to the next one.
- Unsynced lyrics keep upstream's moving line.

## Left to the builder

Type names, view structure, animations, artwork drawing, the aliases for reciter
and surah names, the format of the bundled times, and the exact list of
reciters.

# Sakina (سكينة)

Sakina is a free, open-source macOS app that turns the MacBook notch into a calm, useful space, with prayer times and the adhan, adhkar and tasbeeh, Quran radio, music controls, calendar and reminders, a file shelf and system HUDs.

Sakina is in early development and has no published release yet.

## Prayer times

- A Prayer tab in the notch shows today's times, a countdown to the next prayer and the Hijri date.
- At prayer time the notch shows an alert and plays the adhan, pausing your music while it plays. Each prayer can use the adhan, a silent alert or nothing, and the adhan has its own volume.
- The adhan plays only while Sakina is open and your Mac is awake. If a prayer starts while the Mac is asleep, the notch shows it without sound when the Mac wakes. To open Sakina after a restart, turn on "Launch at login" in Settings.
- Times are calculated on your Mac. Use your location, or choose a city from the list, which covers Arab League countries and Turkey. If you use your location, it is sent to Apple to look up the city name.
- The calculation method follows your country, or you can choose one yourself: Egypt, Saudi Arabia, Kuwait, Qatar, the United Arab Emirates, Jordan, Algeria, Turkey or Muslim World League. You can also use the Hanafi Asr and adjust each prayer by up to 30 minutes.

### Accuracy

The times were compared with official timetables for selected cities in Egypt, Saudi Arabia, Qatar, the United Arab Emirates, Jordan, Algeria and Turkey. Known limits:

- Kuwait has not been checked against an official timetable.
- Egypt was checked for Cairo and Aswan only, Qatar for Doha only, Jordan for Amman only, and Algeria for Algiers and Adrar only.
- In Al Ain, sunrise can be shown 2 minutes late. Sakina calculates for the place where you are, while an official table can cover a whole region, so times away from the main cities can differ by several minutes. In Qatar the difference from the Doha table reaches 5 minutes in the far west.
- In Dubai, Maghrib was 1 minute early on 4 of the 13 days compared.
- In Saudi Arabia, 6 of the 6,570 days checked (18 cities, all of 2027) have a prayer shown 2 minutes early.
- Countries without a method of their own use Muslim World League, which has not been checked against their official times.
- Above about 48°N, summer Fajr and Isha are estimates.

## Worship

The Prayer tab has five pages. Four are for worship, and the fifth is the [Quran](#quran). Icons on its side switch between them, and the tab remembers the last one.

- **Times** shows the prayer times. Once a prayer's time has come, click it to mark it as prayed. Click again to clear the mark.
- **My day** has the regular sunnah prayers, Duha, Witr and any worship you add yourself. It also counts the Quran pages you read today and shows the page you are on.
- **Adhkar** has the morning, evening and after-prayer adhkar, and your own. It shows one dhikr at a time with its source, and each click counts. The morning adhkar open from Fajr until Asr, and the evening adhkar from Asr.
- **Tasbeeh** counts a phrase, with a target of 33, 100 or none, and keeps the total of the day.
- A dhikr reminder can show a short phrase below the notch for 8 seconds, without sound. It is off until you turn it on. Choose how often it comes, from every 15 minutes to every 2 hours, and between which hours. It is skipped while an adhan alert or a system alert (battery, volume or brightness) is showing in the notch, while the notch is open, while an app is full screen, and while the Mac is asleep or locked.
- In Settings, the Worship page has the reminder, your daily Quran pages and current page, the sunnah prayers, extra worship and your own adhkar.
- A day runs from Fajr to Fajr, so Isha or Witr marked after midnight counts for the day before. If you have not set a location, the day changes at midnight.
- Marks and counts are saved on your Mac and are not sent anywhere.

### Texts and sources

- The adhkar come from Hisn al-Muslim by Sa'id ibn Ali ibn Wahf al-Qahtani, through [HisnElMuslim](https://github.com/asellam/HisnElMuslim) by Abdellah Sellam (MIT).
- The morning and evening adhkar were compared with a second copy, [Morning-And-Evening-Adhkar-DB](https://github.com/Seen-Arabic/Morning-And-Evening-Adhkar-DB) by Seen Arabic (MIT). That copy does not have 8 of the 14 after-prayer adhkar, so those 8 were not compared.
- In the adhkar, Ayat al-Kursi and the last three surahs of the Quran are identical to the text of the [Tanzil Project](https://tanzil.net) (CC BY 3.0). The surah names and page numbers are from Tanzil too, with six names respelled for display.
- The adhkar are shown in the IBM Plex Sans Arabic font (OFL 1.1).
- The adhkar are in Arabic in both languages of the app. There is no English translation yet, because the ones we found come from sites that do not state their terms of reuse. We will add one when we have permission.

## Quran

The Prayer tab has a Quran page with two parts, Radio and Surahs. Nothing starts playing by itself.

- **Radio** plays the national Quran stations of Cairo, Jordan, Algeria, Sharjah and Qatar, and 25 stations with one reciter each. Saudi Arabia and Kuwait open the station's official page instead. Live radio has no verses, because no station sends its place in the recitation.
- **Surahs** plays any surah by one of 25 reciters and, for most of them, shows the verse being recited. You can pause, or go to the previous or next verse.
- Starting a station or a surah pauses your music, and starting music in another app pauses the Quran. The adhan pauses it too, and it comes back after the adhan.
- When a recitation plays in another app, such as Spotify or Music, its verses can show below the artist on Home. This needs a recording Sakina knows: one of the 25 reciters except Abdullah Al-Juhani, with a length within 1 second of the recording Sakina has times for. For any other recording it shows no verses. The same length is a strong sign of the same recording but not proof, so you can turn verses off in Settings.
- **Lyrics** for songs can show in the same place. They are off until you turn them on in Settings, on the "Quran and lyrics" page. Quran text found in lyrics is not shown.

### What leaves your Mac

- When you play a station or a surah, your Mac connects to the server that streams it, as it does when you open a website.
- When lyrics are on, the title, artist, album and length of the song that is playing go to [LRCLIB](https://lrclib.net), with the version of Sakina. With Now Playing as the music source, this covers anything that plays, even a video in a browser. A track recognised as a recitation is not sent.
- Recitations are recognised on your Mac, and nothing is sent for it.

### Sources

- The whole Quran text is Tanzil's Simple text, version 1.1, bundled without changes. Every verse shown during a recitation comes from it.
- The recordings, the times of their verses and the reciters' stations come from [mp3quran.net](https://www.mp3quran.net). Sakina bundles the times and streams the audio. The times are made automatically and can be wrong, so a surah plays without verses when its times do not follow the text or its recording has no exact position.
- The national Quran radio stations belong to their broadcasters. Sakina links to them, and does not record or relay them.
- The lyrics come from [LRCLIB](https://lrclib.net), where users add them. If it has none for a song playing in Music, Sakina shows the lyrics saved in Music. Lyrics are not part of the app.

## Languages

Arabic is in progress. The prayer, worship and Quran screens are in English and Arabic, but many screens inherited from Boring Notch are not translated yet.

If Sakina is in Arabic but your Mac is not, the Settings window stays left to right. The notch itself is right to left.

## Roadmap

Done:

1. Prayer times and the adhan
2. Worship: adhkar, tasbeeh, the dhikr reminder, and prayer and Quran marks
3. Quran radio, with verses and lyrics beside what is playing

Next, in this order:

4. One priority order for what the closed notch shows, and productivity: timed tasks, focus timers, habits, daily history and a Today view
5. Utilities: clipboard history and link cleaning, a system monitor, keep-awake, one-tap shortcuts and selective alerts
6. Look: island and clock styles, a companion and a YouTube panel
7. Lock screen: radio, timer, headphones and charging
8. Release 1.0: an adhan that respects Focus, a full pass over Arabic and English, a performance budget, a Homebrew cask and a review of the religious content

## Requirements

- macOS 14 Sonoma or later
- Xcode 26.3 or later to build from source

## Building from source

```bash
git clone https://github.com/obadasemary/sakina.git
cd sakina
xcodebuild -project boringNotch.xcodeproj -scheme boringNotch -configuration Debug -destination 'platform=macOS' -derivedDataPath build/dd CODE_SIGNING_ALLOWED=NO build
```

The app is built at `build/dd/Build/Products/Debug/Sakina.app`.

To publish a version, see [Releasing Sakina](docs/release.md).

## Based on Boring Notch

Sakina is a fork of [Boring Notch](https://github.com/TheBoredTeam/boring.notch) by TheBoredTeam and its contributors. Most of the app is their work.

## License

Sakina is licensed under [GPL-3.0](LICENSE). Third-party licenses are listed in [THIRD_PARTY_LICENSES](THIRD_PARTY_LICENSES).

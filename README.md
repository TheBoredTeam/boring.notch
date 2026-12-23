# Sakina (سكينة)

Sakina is a free, open-source macOS app that turns the MacBook notch into a calm, useful space, with prayer times and the adhan, music controls, calendar and reminders, a file shelf and system HUDs.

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
- In Saudi Arabia, 6 of the 6,570 days checked (18 cities, all of 2027) have a prayer shown 2 minutes early.
- Countries without a method of their own use Muslim World League, which has not been checked against their official times.
- Above about 48°N, summer Fajr and Isha are estimates.

## Languages

Arabic is in progress. The prayer screens are in English and Arabic, but many screens inherited from Boring Notch are not translated yet.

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

## Based on Boring Notch

Sakina is a fork of [Boring Notch](https://github.com/TheBoredTeam/boring.notch) by TheBoredTeam and its contributors. Most of the app is their work.

## License

Sakina is licensed under [GPL-3.0](LICENSE). Third-party licenses are listed in [THIRD_PARTY_LICENSES](THIRD_PARTY_LICENSES).

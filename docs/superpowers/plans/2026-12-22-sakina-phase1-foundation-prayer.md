# Sakina Phase 1 — Foundation + Prayer Core Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Turn the Boring Notch fork into "Sakina", with correct offline
prayer times, the Hijri date, an adhan alert in the notch, and a signed,
notarized, auto-updating release.

**Architecture:** Pure logic (prayer math, Hijri, scheduling, notch-slot
priority) lives in a new local Swift package `SakinaKit` that is tested with
`swift test`. That way we don't need an Xcode test target, and upstream's
project changes as little as possible. App UI lives in
`boringNotch/Sakina/`, which the synchronized root group picks up
automatically. Upstream files are touched only at integration points:
tab enum, tab list, `ContentView` switch, `SneakContentType`, Info.plist,
project settings.

**Tech Stack:** Swift 6 / SwiftUI / AppKit, macOS 14+, Xcode 26.3,
`batoulapps/adhan-swift` 1.5.0 (MIT), Sparkle (already in upstream),
Defaults (already in upstream), Core Location, AVFoundation.

**Spec:** `docs/superpowers/specs/2026-12-22-sakina-design.md`
**Roadmap:** `docs/superpowers/plans/2026-12-22-sakina-roadmap.md`

## Global Constraints

- License stays GPL-3.0; keep `LICENSE` and `THIRD_PARTY_LICENSES`; About credits Boring Notch.
- Name "Sakina" (Arabic "سكينة"). Bundle ID `io.github.obadasemary.sakina`, helper `io.github.obadasemary.sakina.XPCHelper`. Never changed afterwards.
- Runtime macOS 14.0+ (`MACOSX_DEPLOYMENT_TARGET = 14.0`, unchanged).
- No account, no server of our own; all user data local.
- Every user-visible string goes in `boringNotch/Localizable.xcstrings` with `en` and `ar` values; layouts must be correct under `-AppleLanguages "(ar)"`.
- Prayer times computed locally; validated against official timetables for Egypt, Saudi Arabia, Kuwait, Jordan, Algeria and Turkey (Diyanet) within ±1 minute; per-prayer manual offsets.
- Adhan plays when the Mac is awake and the app runs. If the Mac slept through a prayer, show a late notice on wake, never a delayed adhan.
- Closed-notch priority (spec): system alerts → adhan → task start → now playing / radio → running timer → companion. In Phase 1 only adhan and the upstream sneak peeks exist, so the rule is: while the adhan is showing, `.music` sneak peeks are suppressed, and battery/HUD still show. The general `NotchSlotArbiter` is deferred to Phase 4, when task-start and timer become its second and third consumers. Adhan pauses music or radio and resumes it after.
- "Adhan respects Focus" is deferred to Phase 8: reading Focus needs `INFocusStatusCenter` and the Communication Notifications entitlement, which has to be checked against Developer ID signing first.
- Mockups first: before building any user-visible surface (Task 6 settings pane, Task 7 prayer tab and adhan view), show the user a mockup (`html_preview` / `html_render`) and wait for approval.
- Don't use NotchAR's name, icon, copy or visuals.
- No explanatory comments in new code. Each commit has a subject under 72 characters, a blank line, and a body that says what changed and why.
- Work on branch `feature/phase1-foundation-prayer`.
- Task order: 1 → 2 → 3/4/5 (independent) → 6 → 7. Tasks 2–5 need no GitHub or Apple account, so they can start locally before Task 1's fork exists. Task 8 starts as soon as the Apple Developer account is active, whatever the state of Tasks 2–7.

## Review Focus

1. **Midnight rollover:** after Isha, "next prayer" is tomorrow's Fajr, computed for tomorrow's date. Pinned in Task 5.
2. **Sleep across a prayer time:** on wake, show only a late notice, no adhan audio. Each missed prayer gets one notice. Pinned in Task 5 and Task 7.
3. **Location denied or unavailable:** fall back to the manually chosen city, no crash, and show a prompt to choose a city. Pinned in Task 6.
4. **Media already paused before the adhan:** after the adhan, don't start playback the user had stopped. Pinned in Task 7.
5. **Time zone change or travel:** times recompute when the system time zone or location changes, and the schedule moves too. Pinned in Task 5 and Task 6.

---

### Task 1: Fork and rebrand to Sakina

**Files:**
- Modify: `boringNotch.xcodeproj/project.pbxproj` (PRODUCT_NAME, PRODUCT_BUNDLE_IDENTIFIER ×2, INFOPLIST_KEY_CFBundleDisplayName)
- Modify: `boringNotch/Info.plist` (`SUFeedURL`, `SUPublicEDKey`)
- Modify: `boringNotch/Assets.xcassets/AppIcon.appiconset/*` (placeholder crescent icon until the designed icon is approved)
- Modify: `README.md` (Sakina README with a "Based on Boring Notch" credit)
- Modify: the About settings view (find with `grep -rn "case .about" boringNotch/components/Settings`): add the Boring Notch credit and GPL-3.0 link
- Modify: `boringNotch/XPCHelperClient/XPCHelperClient.swift:8` and `BoringNotchXPCHelper/BoringNotchXPCHelperProtocol.swift:28` (hardcoded XPC service name `theboringteam.boringnotch.BoringNotchXPCHelper` → the new helper bundle ID)
- Modify: `boringNotch/components/Tips/TipStore.swift:23,45`, `boringNotch/components/Notch/BoringExtrasMenu.swift:46`, `boringNotch/components/Settings/SettingsView.swift:873`, `boringNotch/components/Onboarding/WelcomeView.swift:65`, imagesets `logo`, `logo2`, `theboringteam` (upstream links, IDs and logos)
- Modify: `updater/appcast.xml` (reset to an empty Sakina appcast)
- Delete: `.github/workflows/release.yml`, `nightly.yml`, `crowdin.yml`, `static.yml`, `base_ref_check*.yml` (they use upstream secrets and infrastructure)

- [ ] **Step 0:** Commit the spec and plans (`docs/superpowers/`) as the branch's first commit.
- [ ] **Step 1:** Fork `TheBoredTeam/boring.notch` to `obadasemary/sakina`. Add it as remote `origin` (`upstream` already points to TheBoredTeam). Create the branch `feature/phase1-foundation-prayer`.
- [ ] **Step 2:** Set `PRODUCT_NAME = "Sakina"`, the bundle IDs from Global Constraints, and display name `Sakina`. Set `SUFeedURL` to `https://obadasemary.github.io/sakina/appcast.xml`.
- [ ] **Step 3:** Generate a new Sparkle EdDSA key pair with Sparkle's `generate_keys`. Put the public key in `SUPublicEDKey`, and keep the private key for the `SPARKLE_PRIVATE_KEY` secret in Task 9. Never commit the private key.
- [ ] **Step 4:** Build. Run: `xcodebuild -project boringNotch.xcodeproj -scheme boringNotch -configuration Debug -destination 'platform=macOS' -derivedDataPath build/dd CODE_SIGNING_ALLOWED=NO build`. Expected: `** BUILD SUCCEEDED **`, and `build/dd/Build/Products/Debug/Sakina.app`.
- [ ] **Step 5:** Check the built Info.plist. Run: `/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' <DerivedData>/Sakina.app/Contents/Info.plist`. Expected: `io.github.obadasemary.sakina`.
- [ ] **Step 6:** Rebrand sweep. Run: `grep -rniE "theboringteam|TheBoredTeam|Boring Notch|boring\.notch" boringNotch BoringNotchXPCHelper | grep -v "Created by"`. Expected: hits only in the About credit and `Localizable.xcstrings` entries for that credit.
- [ ] **Step 7:** Launch check. Run `open build/dd/Build/Products/Debug/Sakina.app` and use a feature that goes through the XPC helper (keyboard backlight or brightness HUD). Expected: no `NSXPCConnection` invalidation in `log stream --predicate 'process == "Sakina"'`.
- [ ] **Step 8:** Commit with the subject "Rebrand fork as Sakina", then push.

### Task 2: SakinaKit package and prayer-time calculation

**Files:**
- Create: `Packages/SakinaKit/Package.swift` (swift-tools 6.0, platforms `.macOS(.v14)`, library `SakinaKit`, dependency `https://github.com/batoulapps/adhan-swift` from `1.5.0`)
- Create: `Packages/SakinaKit/Sources/SakinaKit/Prayer/PrayerMethodPreset.swift`
- Create: `Packages/SakinaKit/Sources/SakinaKit/Prayer/PrayerCalculator.swift`
- Create: `Packages/SakinaKit/Tests/SakinaKitTests/PrayerCalculatorTests.swift`
- Modify: `boringNotch.xcodeproj/project.pbxproj` (add the local package and link `SakinaKit` to the app target)
- Create: `.github/workflows/sakinakit-tests.yml` (on push/PR: `macos-15` runner, `swift test --package-path Packages/SakinaKit`)

**Interfaces:**
- Produces:
  - `public enum SakinaPrayer: String, CaseIterable, Codable, Sendable { case fajr, sunrise, dhuhr, asr, maghrib, isha }`
  - `public enum PrayerMethodPreset: String, CaseIterable, Codable, Sendable { case egypt, saudi, kuwait, jordan, algeria, turkey, muslimWorldLeague }`, with `public static func forCountry(_ isoCode: String?) -> PrayerMethodPreset`
  - `public struct PrayerSettings: Codable, Equatable, Sendable { var preset: PrayerMethodPreset; var hanafiAsr: Bool; var offsetsMinutes: [SakinaPrayer: Int] }`
  - `public struct PrayerLocation: Codable, Equatable, Sendable { var latitude: Double; var longitude: Double; var timeZoneID: String; var countryCode: String?; var displayName: String }`
  - `public struct DayPrayerTimes: Equatable, Sendable { let day: DateComponents; let times: [SakinaPrayer: Date] }`
  - `public enum PrayerCalculator { public static func times(on day: DateComponents, at: PrayerLocation, settings: PrayerSettings) -> DayPrayerTimes }`

- [ ] **Step 1: Write the failing tests** in `PrayerCalculatorTests.swift`:
  - `testCountryMapping`: `forCountry("EG") == .egypt`, `"SA" == .saudi`, `"KW" == .kuwait`, `"JO" == .jordan`, `"DZ" == .algeria`, `"TR" == .turkey`, `"FR" == .muslimWorldLeague`, `nil == .muslimWorldLeague`.
  - `testOffsetsShiftTimes`: Cairo (30.0444, 31.2357, `Africa/Cairo`) on 2027-01-15 with `offsetsMinutes[.fajr] = 2`. Expected: fajr is exactly 120 s later than with no offsets, and dhuhr is unchanged.
  - `testHanafiAsrIsLater`: the same day and place. Expected: asr with `hanafiAsr = true` is later than with `false`.
  - `testOrdering`: for every preset at Istanbul (41.0082, 28.9784, `Europe/Istanbul`) on 2027-06-21, expected times strictly increase from fajr to isha.
- [ ] **Step 2:** Run `swift test --package-path Packages/SakinaKit`. Expected: compile FAIL (types undefined).
- [ ] **Step 3:** Implement. Map the presets to Adhan parameters: egypt → `.egyptian`, saudi → `.ummAlQura`, kuwait → `.kuwait`, turkey → `.turkey`, muslimWorldLeague → `.muslimWorldLeague`. jordan → `.other` with fajr 18° and isha 18°. algeria → `.other` with fajr 18° and isha 17°. Task 3's fixtures tune jordan and algeria. Set `madhab` from `hanafiAsr`, put the offsets into `adjustments`, and set `highLatitudeRule = HighLatitudeRule.recommended(for: coordinates)`, which Adhan provides as a static func. Build the dates with the location's time zone.
- [ ] **Step 4:** Run the tests. Expected: PASS.
- [ ] **Step 5:** Link the package into the app. Build with the Task 1 command. Expected: `** BUILD SUCCEEDED **`.
- [ ] **Step 6:** Commit with the subject "Add SakinaKit with offline prayer-time calculation".

### Task 3: Validate against official timetables

**Files:**
- Create: `Packages/SakinaKit/Tests/SakinaKitTests/Fixtures/official-timetables.json`
- Create: `Packages/SakinaKit/Tests/SakinaKitTests/OfficialTimetableTests.swift`
- Modify: `PrayerMethodPreset.swift` (jordan/algeria angles or method adjustments, only if the fixtures need it)

- [ ] **Step 1:** Build the fixture file. For each city, take two dates (2027-01-15 and 2027-06-21) from the official source, and record the source URL and retrieval date for each entry. Times must be transcribed from a fetched official page or PDF, never from our calculator or a calculation-based API such as Aladhan. If a country's source can't be reached, leave that country out and mark it "unvalidated" in the PR description. Sources: Cairo (Egyptian General Authority of Survey / Dar al-Ifta), Makkah (Umm al-Qura calendar), Kuwait City (Kuwait Awqaf), Amman (Jordan Ministry of Awqaf), Algiers (Algeria Ministry of Religious Affairs), Istanbul (Diyanet, `namazvakitleri.diyanet.gov.tr`). Schema: `[{ "city", "lat", "lon", "tz", "country", "date": "YYYY-MM-DD", "source", "times": { "fajr": "HH:mm", ... "isha": "HH:mm" } }]`.
- [ ] **Step 2:** Write `testMatchesOfficialTimetables`. For each entry, use the `forCountry(country)` preset with no offsets. Expected: every prayer is within 60 s of the official time, and a failure message names the city, date, prayer, ours and theirs.
- [ ] **Step 3:** Run it. Expected: it may FAIL for jordan, algeria or turkey.
- [ ] **Step 4:** Before tuning a failing preset, add two more dates for that city: 2027-03-20 and 2027-09-23. Then tune only that preset's angles or method adjustments until all four dates pass. Don't touch other presets.
- [ ] **Step 5:** Run the full suite. Expected: PASS.
- [ ] **Step 6:** Commit with the subject "Validate prayer presets against official timetables".

### Task 4: Hijri date

**Files:**
- Create: `Packages/SakinaKit/Sources/SakinaKit/Calendar/HijriDate.swift`
- Create: `Packages/SakinaKit/Tests/SakinaKitTests/HijriDateTests.swift`

**Interfaces:**
- Produces: `public enum HijriDate { public static func components(for date: Date, timeZone: TimeZone, dayOffset: Int = 0) -> (year: Int, month: Int, day: Int); public static func string(for date: Date, timeZone: TimeZone, locale: Locale, dayOffset: Int = 0) -> String }`

- [ ] **Step 1: Write the failing tests:**
  - `testRamadan1446Start`: 2025-03-01 12:00 `Asia/Riyadh` gives `(1446, 9, 1)`.
  - `testDayOffset`: the same date with `dayOffset: -1` gives year 1446, month 8, and day ≥ 29 (the last day of Sha'ban).
  - `testArabicString`: the string for 2025-03-01 with locale `ar` contains `"رمضان"` and `"1446"` or `"١٤٤٦"`.
- [ ] **Step 2:** Run. Expected: FAIL.
- [ ] **Step 3:** Implement with `Calendar(identifier: .islamicUmmAlQura)`. Apply the day offset as day arithmetic before the conversion.
- [ ] **Step 4:** Run. Expected: PASS.
- [ ] **Step 5:** Commit with the subject "Add Hijri date formatting".

### Task 5: Prayer scheduler (next prayer, rollover, missed while asleep)

**Files:**
- Create: `Packages/SakinaKit/Sources/SakinaKit/Prayer/PrayerScheduler.swift`
- Create: `Packages/SakinaKit/Tests/SakinaKitTests/PrayerSchedulerTests.swift`

**Interfaces:**
- Consumes: `PrayerCalculator.times`, `PrayerLocation`, `PrayerSettings`, `SakinaPrayer` (Task 2).
- Produces:
  - `public struct PrayerEvent: Equatable, Sendable { let prayer: SakinaPrayer; let time: Date }`
  - `public struct PrayerScheduler: Sendable { public init(location: PrayerLocation, settings: PrayerSettings); public func next(after now: Date) -> PrayerEvent; public func current(at now: Date) -> PrayerEvent?; public func missed(from sleepStart: Date, to wake: Date) -> [PrayerEvent]; public func today(at now: Date) -> DayPrayerTimes }`
  - `next` and `missed` skip `.sunrise`, which is never an adhan event.

- [ ] **Step 1: Write the failing tests** (Cairo, 2027-01-15):
  - `testNextBeforeFajr`: 01:00 local gives fajr of the same day.
  - `testNextAfterIshaRollsToTomorrowFajr`: 23:30 local gives fajr of 2027-01-16, equal to `PrayerCalculator.times(on: 2027-01-16…)[.fajr]`.
  - `testSunriseNeverNext`: just after fajr, `next` gives dhuhr.
  - `testMissedAcrossSleep`: sleep from 11:00 to 16:30 gives `[dhuhr, asr]` in order. Sleep from 23:00 to 06:30 the next day gives `[fajr]` of the 16th.
  - `testTimeZoneChange`: build schedulers for the same instant with Cairo and with Istanbul `PrayerLocation`. Expected: different `next` times, each in its own zone's day.
- [ ] **Step 2:** Run. Expected: FAIL.
- [ ] **Step 3:** Implement. Compute the days in `location.timeZoneID`. For `missed`, walk each day from `sleepStart` to `wake`.
- [ ] **Step 4:** Run. Expected: PASS.
- [ ] **Step 5:** Commit with the subject "Add prayer scheduler with rollover and missed detection".

### Task 6: Location and prayer settings in the app

**Files:**
- Create: `boringNotch/Sakina/Location/PrayerLocationProvider.swift`
- Create: `boringNotch/Sakina/Location/CityCatalog.swift` (bundled list: ~200 cities with lat, lon, tz and country, covering at least every Arab League country's capital and major cities, plus Turkey's 81 province centers)
- Create: `boringNotch/Sakina/Settings/PrayerSettingsView.swift`
- Create: `boringNotch/Sakina/Settings/SakinaDefaults.swift` (`Defaults.Keys`: `prayerSettings`, `prayerLocation`, `useAutomaticLocation`, `hijriDayOffset`)
- Modify: `boringNotch/enums/generic.swift` (`SettingsEnum` gets `case prayer`)
- Modify: the settings sidebar file that switches on `SettingsEnum` (find with `grep -rn "case .shelf" boringNotch/components/Settings`), adding the "Prayer / الصلاة" pane
- Modify: `boringNotch/Info.plist` (`NSLocationUsageDescription`, en + ar via InfoPlist.xcstrings)
- Modify: `boringNotch/boringNotch.entitlements` (`com.apple.security.personal-information.location` if hardened runtime requires it)
- Modify: `boringNotch/Localizable.xcstrings`

**Interfaces:**
- Consumes: `PrayerLocation`, `PrayerSettings`, `PrayerMethodPreset.forCountry` (Task 2).
- Produces: `@MainActor @Observable final class PrayerLocationProvider { static let shared; private(set) var location: PrayerLocation?; private(set) var needsManualCity: Bool; func start(); func setManualCity(_ city: PrayerLocation) }`. It publishes changes when Core Location moves more than 5 km, and on `NSSystemTimeZoneDidChange`.

- [ ] **Step 0:** Show the user a settings-pane mockup in English and Arabic and wait for approval.
- [ ] **Step 1:** Implement `PrayerLocationProvider`. Use Core Location with `CLGeocoder` reverse geocoding to get `countryCode` and `displayName`. If authorization is denied or restricted, or there's no fix within 15 s, set `needsManualCity = true` and use the stored manual city.
- [ ] **Step 2:** Implement the settings pane: automatic location toggle, city picker (searchable `CityCatalog`), method preset picker (defaulting to `forCountry`), Hanafi Asr toggle, per-prayer offset steppers (−30…+30), and Hijri day offset (−2…+2). Add all strings in en + ar.
- [ ] **Step 3:** Manually verify location denied: build and run, deny location in the prompt. Expected: no crash, the pane shows "Choose your city / اختر مدينتك", and picking Cairo sets the location.
- [ ] **Step 4:** Manually verify the time zone change: with Cairo set, change the system time zone to Istanbul. Expected: the provider publishes and the times change (checked in Task 7's UI or a debug log).
- [ ] **Step 5:** Manually verify RTL: run with `-AppleLanguages "(ar)"`. Expected: the pane mirrors correctly, with no clipped Arabic.
- [ ] **Step 6:** Commit with the subject "Add prayer location and settings pane".

### Task 7: Prayer tab and adhan alert

**Files:**
- Create: `boringNotch/Sakina/Prayer/PrayerViewModel.swift`
- Create: `boringNotch/Sakina/Prayer/PrayerTabView.swift`
- Create: `boringNotch/Sakina/Prayer/AdhanController.swift`
- Create: `boringNotch/Sakina/Prayer/AdhanSneakView.swift`
- Create: `boringNotch/Sakina/Resources/Adhan/` (one default adhan audio file whose license allows redistribution; record its source and license in `THIRD_PARTY_LICENSES`)
- Modify: `boringNotch/enums/generic.swift` (`NotchViews` gets `case prayer`)
- Modify: `boringNotch/components/Tabs/TabSelectionView.swift` (append `TabModel(label: "Prayer", icon: "moon.stars.fill", view: .prayer)`)
- Modify: `boringNotch/ContentView.swift:347` (`case .prayer: PrayerTabView()`), plus the closed-notch branch that renders `AdhanSneakView` when `SneakContentType.adhan` is showing
- Modify: `boringNotch/BoringViewCoordinator.swift:13` (`SneakContentType` gets `case adhan`), and its sneak-peek entry point drops `.music` requests while an adhan is showing
- Modify: `boringNotch/ContentView.swift:287` and `:304` (both generic-HUD conditions exclude `.music` and `.battery`; add `&& coordinator.sneakPeek.type != .adhan` so the adhan isn't drawn as a volume-style HUD)
- Modify: `boringNotch/Localizable.xcstrings`

**Interfaces:**
- Consumes: `PrayerScheduler` (Task 5), `HijriDate` (Task 4), `PrayerLocationProvider` (Task 6), and `MusicManager.shared.isPlaying`, `.pause()` and `.play()` (`boringNotch/managers/MusicManager.swift:35,602,608`).
- Produces: `@MainActor final class AdhanController { static let shared; func start(); func playNow(_ prayer: SakinaPrayer) }`, plus a debug-only menu item "Test adhan in 10 s".

- [ ] **Step 0:** Show the user mockups of the prayer tab and the closed-notch adhan view, in English and Arabic, and wait for approval.
- [ ] **Step 1:** Build `PrayerViewModel`. It holds today's times, the next prayer, a countdown that refreshes each second only while the tab is visible, and the Hijri string. It rebuilds its `PrayerScheduler` when the location or settings change.
- [ ] **Step 2:** Build `PrayerTabView`. It shows the Hijri date, the city, the five prayers plus sunrise with the next one highlighted, and the countdown. Check it in English and Arabic.
- [ ] **Step 3:** Build `AdhanController`. It schedules a single timer for `next(after: now)`, and re-arms it after each fire, on wake (`NSWorkspace.didWakeNotification`) and on any location, settings or time zone change. When it fires:
  - It shows the `.adhan` sneak peek, and music sneak peeks are suppressed until it ends.
  - It records `wasPlaying = MusicManager.shared.isPlaying`. If true, it pauses the music and plays the adhan with `AVAudioPlayer`.
  - When the audio finishes or the user stops it, it calls `play()` only if `wasPlaying` was true, and then hides the sneak peek.
- [ ] **Step 4:** Handle sleep. On `willSleep`, store the sleep time. On wake, run `missed(from:to:)`. For each missed prayer, show a silent late notice ("Missed Dhuhr at 12:01 / فاتك الظهر ١٢:٠١"), one notice per prayer and no audio. Then re-arm.
- [ ] **Step 5:** Manually verify the adhan: use the debug "Test adhan in 10 s" with music playing. Expected: the notch shows the adhan, the music pauses, the adhan plays, and the music resumes after.
- [ ] **Step 6:** Manually verify priority: during the test adhan, skip a track in Music. Expected: the adhan stays in the notch and no music sneak peek replaces it.
- [ ] **Step 6b:** Manually verify paused media: pause the music first, then test the adhan. Expected: the music stays paused after the adhan.
- [ ] **Step 7:** Manually verify the late notice: set Dhuhr to 2 min ahead with an offset, then sleep the Mac (`pmset sleepnow`) for 3 min and wake it. Expected: one silent late notice for Dhuhr, no audio.
- [ ] **Step 8:** Check Arabic: run with `-AppleLanguages "(ar)"`. Expected: the tab and sneak view are mirrored, with Arabic prayer names and correct digits.
- [ ] **Step 9:** Commit with the subject "Add prayer tab and adhan alert in the notch".

### Task 8: Signed, notarized release with auto-update

> **Updated 2026-12-24.** The steps below are the original plan. What was built is described in `docs/release.md`. The differences:
> - The workflow is `.github/workflows/release.yml`, and its scripts are in `scripts/release/`, so the same build runs on a Mac.
> - Signing settings are passed at build time. The Xcode project keeps ad-hoc signing, so builds without a certificate still work.
> - The team is `KM569NM77P`. It is in the script, so `APPLE_TEAM_ID` is not a secret. `KEYCHAIN_PASSWORD` is not needed either.
> - The app and the DMG are both notarized and stapled.
> - Tags are `vX.Y.Z` only. The app has no beta channel, so a beta tag would be offered to everyone. The first release is `v0.1.0`, and the update check needs `v0.1.1`.

**Prerequisite:** the user's Apple Developer Program membership is active. This task doesn't depend on Tasks 2–7.

**Files:**
- Create: `.github/workflows/sakina-release.yml`
- Create: `scripts/release/notarize.sh`
- Modify: `boringNotch.xcodeproj/project.pbxproj` (Release: `CODE_SIGN_IDENTITY = "Developer ID Application"`, `ENABLE_HARDENED_RUNTIME = YES`, `DEVELOPMENT_TEAM = <team id>`, for the app and XPC helper)
- Modify: `Configuration/dmg/create_dmg.sh` / `Configuration/dmg/dmgbuild_settings.py` (Sakina name and background)
- Reference: `.github/workflows/build_reusable.yml:102-133` (upstream's working `xcodebuild clean archive … -scheme boringNotch -destination "generic/platform=macOS"` and `-exportArchive`; reuse these flags)

- [ ] **Step 1:** Add the repository secrets: `BUILD_CERTIFICATE_BASE64`, `P12_PASSWORD`, `KEYCHAIN_PASSWORD`, `APPLE_ID`, `APPLE_TEAM_ID`, `APPLE_APP_PASSWORD` (app-specific password for `notarytool`), and `SPARKLE_PRIVATE_KEY` (from Task 1). The user enters them in GitHub; they never appear in chat or in files.
- [ ] **Step 2:** Write the workflow. It triggers on tag `v*` and runs on `macos-15`:
  1. import the certificate into a temporary keychain;
  2. `xcodebuild archive` Release, then `-exportArchive` with `method = developer-id`;
  3. sign the DMG;
  4. `xcrun notarytool submit --wait` on the DMG;
  5. `xcrun stapler staple`;
  6. sign it with Sparkle `sign_update` and run `generate_appcast`;
  7. upload the DMG to the GitHub release;
  8. push `appcast.xml` to the `gh-pages` branch.
- [ ] **Step 3:** Push tag `v0.1.0-beta.1`. Expected: the workflow is green.
- [ ] **Step 4:** Check Gatekeeper on a clean user account. Download the DMG with a browser so it gets quarantined, and run `spctl -a -vv /Applications/Sakina.app`. Expected: `accepted` and `source=Notarized Developer ID`. Double-click opens it with no warning dialog.
- [ ] **Step 5:** Check auto-update: install `v0.1.0-beta.1` and push `v0.1.0-beta.2`. Run "Check for Updates…". Expected: Sparkle offers beta.2 and installs it.
- [ ] **Step 6:** Commit with the subject "Add signed and notarized release pipeline". Then open the PR from `feature/phase1-foundation-prayer` to `main` on `obadasemary/sakina`.

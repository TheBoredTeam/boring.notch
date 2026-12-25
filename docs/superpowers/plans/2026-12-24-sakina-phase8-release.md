# Sakina phase 8: Release 1.0

Status: approved by the user on 2026-12-24. App code waits for phase 8's turn, after phase 7. The performance script and the Arabic check touch no app code, so they are already done.

The signed release workflow and in-app updates are done (`docs/release.md`). Four pieces are left. A, B and C change app code, and D does not. Suggested order: A, C, B, then D. The language pass comes after the other code so it covers every new string.

## A. The adhan respects Focus

**Goal:** a setting "Quiet the adhan during Focus", off by default. When it is on and a Focus is active, the adhan shows in the notch without sound.

**What we know**
- `INFocusStatusCenter` is available from macOS 12. It only says whether a Focus is on, not which one.
- `isFocused` can be empty, for example when the user has not given permission.
- The likely requirement is the Communication Notifications entitlement. Discord and ChatGPT, both signed with a Developer ID, carry it together with an embedded provisioning profile. So it is possible outside the App Store.
- Developers report that macOS stops an app at launch if it has this entitlement without a matching profile, or if the profile names a different certificate.

**Step 1: a trial before any interface work.** Build a small test app with its own bundle ID, signed with the Developer ID. Check three cases: no entitlement, the entitlement with a profile, and permission refused. Record what `authorizationStatus` and `isFocused` return with a Focus on and off. The user approves the test App ID and the window first, then turns Focus on and off and answers the permission question.

**Step 2, only if the trial works**
1. The user approves registering the App ID `io.github.obadasemary.sakina` with Communication Notifications, and a Developer ID provisioning profile for it.
2. Add the entitlement for release builds only, so ad-hoc local builds still open.
3. Give the release workflow the profile as a sixth secret. `build.sh` signs with it, and `verify.sh` checks that the profile matches the app, the team and the certificate.
4. Put the decision in SakinaKit, with tests: setting off, not allowed, unknown, Focus on, Focus off. Unknown means the adhan plays, so a prayer is never silenced by mistake.
5. Read the status when the adhan starts, in `AdhanController.beginAdhan`. A Focus that starts during the adhan does not stop it.
6. Show the setting in the adhan section, off by default. Ask for permission only when it is turned on, and say so if it was refused.

**If the trial fails:** leave the setting out of 1.0 and say so in the README. No private APIs and no reading of system Focus files.

**Risk:** a wrong profile makes the released app fail to open. Before publishing, open the signed build once on the user's Mac.

## B. Arabic and English pass

**Where it stands:** `Localizable.xcstrings` has 371 strings, 357 of them in use. The check below lists 206 that still need Arabic: 204 are still English and 2 have Arabic that nobody has reviewed.

**Tasks**
1. Done: `scripts/localization/check_arabic.py` lists strings whose Arabic is missing, unreviewed or the same as the English. CI shows the list on each run and does not fail. Symbols are skipped, and names that stay the same go in `same_in_arabic.txt`. Once the list is empty, add `--strict` so a new gap fails the build.
2. Remove the 14 strings no longer used, and mark symbol-only strings as not for translation.
3. Translate the rest in groups: Settings, onboarding, music, calendar, shelf, system displays. The user reviews one page with the English and Arabic side by side.
4. Review the English too: one style, and no leftover Boring Notch names outside the credits.
5. Check every screen in both languages, right to left in Arabic: the notch, all Settings pages, onboarding, menus and permission questions.
6. The Settings window stays left to right when Sakina is in Arabic and the Mac is not. Fix it or keep it listed as a known limit.
7. Remove the 14 other languages from Boring Notch, so the app offers Arabic and English only.

Religious text is not part of this pass. It stays under its own review.

## C. Performance budget

**Measured on 2026-12-24**, on the user's Mac, with a phase 7 trial build, the notch closed and nothing playing, over 60 s: 0.05% CPU, 94 MB of memory including the media helper, and 7 wake-ups per second. This is one sample, to be repeated.

**Limits**, accepted as a start

| State | CPU, one core | Memory footprint |
|---|---|---|
| Idle, notch closed | 0.5% on average over 5 minutes | 120 MB |
| Music playing, notch closed | 3% | 150 MB |
| Quran radio playing, notch closed | 3% | 150 MB |
| Notch open on any page | 10% | 200 MB |
| After 8 hours of normal use | same as idle | no more than 20 MB above the start |

The DMG stays under 40 MB.

**Tasks**
1. Done: `scripts/performance/measure.py` watches a running Sakina and its helpers without changing them. Put Sakina in the state first, then run it with `idle`, `music`, `radio` or `open`. It takes a minute and prints CPU, memory, wake-ups and a pass or fail. For the idle limit add `--seconds 300`. For the 8-hour row, note the memory at the start, then run it later with `--start-memory`.
2. Measure each state on the release build, before changing anything.
3. Fix only what is over the limit. First places to look: the music bars timer (every 0.3 s), the player's `TimelineView` (every 0.1 s while playing), the blinking face timer in `AnimatedFace`, which is never stopped, and the media helper process.
4. Measure again and keep the results in `docs/performance.md`.

This is measured by hand before each release. CI machines are too uneven for these limits.

## D. Homebrew cask

**The official Homebrew list is not open to Sakina yet.** When the owner submits their own app, Homebrew asks for 90 forks, 90 watchers or 225 stars. When someone else submits it, 30 forks, 30 watchers or 75 stars. Sakina has none today.

**Plan: our own tap**, a public repository `obadasemary/homebrew-sakina`:

```bash
brew install --cask obadasemary/sakina/sakina
```

1. Create the repository, once 0.1.0 is published.
2. Write the cask: the DMG address from the GitHub release, its checksum, macOS 14 or later, `auto_updates true` because Sakina updates itself, quit on uninstall, and `zap` for the app's container.
3. No step that removes the quarantine flag. Sakina is notarized, so it is not needed.
4. Test install, upgrade and uninstall on a separate macOS user account. Never on the user's running copy.
5. After each release, the workflow opens the cask update. This needs a token limited to the tap repository, added by the user as a secret.

This starts only after 0.1.0 is published, because the cask needs a real download.

## Before 1.0

- The user has checked points 4, 5 and 8 of the adhkar review against the printed Hisn al-Muslim.
- Phase 7's lock screen leak fix and the CGSSpace fix are merged.
- An update between two published versions has been tested from inside the app.
- The first open of the signed DMG has been checked on a separate macOS user account.

## Decisions, 2026-12-24

1. Focus: with the setting on, the adhan shows without sound. The setting is off by default.
2. Languages: Arabic and English only.
3. Homebrew: create `obadasemary/homebrew-sakina` after the first release is published.
4. The performance limits are a start, and can be tightened after the first full measurement.

Not approved yet: publishing or tagging a release, and registering the real App ID.

## Sources

- Focus status API: <https://developer.apple.com/documentation/intents/infocusstatuscenter>
- Homebrew's acceptance rules: <https://docs.brew.sh/Package-Acceptance-Policy>
- Cask format: <https://docs.brew.sh/Cask-Cookbook>

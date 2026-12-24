# Releasing Sakina

Pushing a tag such as `v0.1.0` runs [release.yml](../.github/workflows/release.yml). It builds Sakina, signs it with a Developer ID, has Apple notarize the app and the DMG, creates the GitHub release, and adds the version to the update feed. Installed copies then find it with "Check for Updates…".

The feed is `appcast.xml` on the `gh-pages` branch, served at <https://obadasemary.github.io/sakina/appcast.xml>. `updater/appcast.xml` is only the empty feed it started from.

## One-time setup

This was done on 2026-12-24. The certificate expires on 2028-01-23, so repeat steps 1, 2 and the first two secrets before then. Released versions keep working after it expires.

Only the Account Holder of team `KM569NM77P` can do this.

1. Create the certificate. In Xcode, open Settings > Accounts, choose the personal Apple Account and its team, then Manage Certificates > + > Developer ID Application. Apple limits how many can exist, so do not revoke one to make room.
2. Export it. In Keychain Access, open login > My Certificates, right-click "Developer ID Application: … (KM569NM77P)", choose Export, and save `~/Desktop/sakina.p12` with a new password.
3. Create an app-specific password named "Sakina release" at <https://account.apple.com> under Sign-In and Security.
4. Check the Sparkle key. It must already be in the login keychain under the account `sakina`. `generate_keys --account sakina -p` prints its public half, which must match `SUPublicEDKey` in `boringNotch/Info.plist`. On another Mac, restore the saved key first with `generate_keys --account sakina -f <file>`. Never generate a new one, because installed copies trust only this key.
5. Add the five secrets. Run these in Terminal, not in a chat. The ones without `<` ask for the value.

```bash
base64 -i ~/Desktop/sakina.p12 | gh secret set BUILD_CERTIFICATE_BASE64 --repo obadasemary/sakina
gh secret set P12_PASSWORD --repo obadasemary/sakina
gh secret set APPLE_ID --repo obadasemary/sakina
gh secret set APPLE_APP_PASSWORD --repo obadasemary/sakina
SPARKLE_BIN=build/dd/SourcePackages/artifacts/sparkle/Sparkle/bin
"$SPARKLE_BIN/generate_keys" --account sakina -x ~/Desktop/sparkle.key
gh secret set SPARKLE_PRIVATE_KEY --repo obadasemary/sakina < ~/Desktop/sparkle.key
```

6. Move `sakina.p12`, its password and `sparkle.key` to a password manager, then delete both files from the Desktop. If the Sparkle key is lost, installed copies may no longer accept updates.

## Each release

1. Write `docs/releases/vX.Y.Z.md` and merge it to `main`. It becomes the release page and the text shown in the update window.
2. Optional: run the Release workflow by hand with the version. It builds, signs and notarizes, and leaves the DMG on the run without publishing anything.
3. Tag the commit on `main` and push the tag.

```bash
git tag -a vX.Y.Z -m "Sakina X.Y.Z" origin/main
git push origin vX.Y.Z
```

Tags must be `vX.Y.Z`. Beta tags are refused, because the app has no beta channel and everyone would be offered the beta.

The build number is chosen automatically. It starts at the number in `.github/build-number` and then goes one past the highest build in the feed. The versions in the Xcode project are for local builds only.

If the build job fails, nothing has been published, so fix it and run it again. If the publish job fails, use "Re-run failed jobs", which continues with the same DMG and never removes a newer version from the feed. Do not re-run the build job after the release page exists, because the new DMG would not match the published one.

## Building a signed app on this Mac

The same script works without the certificate file. Xcode signs with the team's cloud-managed Developer ID, and `NOTARY_PROFILE` names a login saved with `notarytool store-credentials`.

```bash
python3 -m venv /tmp/sakina-dmg
/tmp/sakina-dmg/bin/pip install --require-hashes -r Configuration/dmg/requirements.txt
PATH="/tmp/sakina-dmg/bin:$PATH" NOTARY_PROFILE=nisab-notary scripts/release/build.sh 0.1.0 273 build/release
```

The app is fully signed and notarized. The DMG is notarized but not signed, because a cloud-managed certificate cannot sign it from the command line. Use it for testing and publish from the workflow.

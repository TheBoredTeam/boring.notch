#!/usr/bin/env bash
set -euo pipefail

APP="${1:?Usage: verify.sh <Sakina.app> <version> <build number>}"
VERSION="${2:?Version required}"
BUILD_NUMBER="${3:?Build number required}"
TEAM_ID="${TEAM_ID:-KM569NM77P}"
FAILED=0

fail() {
  echo "error: $*" >&2
  FAILED=1
}

plist_value() {
  /usr/libexec/PlistBuddy -c "Print :$1" "$APP/Contents/Info.plist" 2>/dev/null || true
}

expect() {
  [[ "$2" == "$3" ]] || fail "$1 is '$2', expected '$3'"
}

expect "Bundle identifier" "$(plist_value CFBundleIdentifier)" "io.github.obadasemary.sakina"
expect "Version" "$(plist_value CFBundleShortVersionString)" "$VERSION"
expect "Build number" "$(plist_value CFBundleVersion)" "$BUILD_NUMBER"
expect "Update feed" "$(plist_value SUFeedURL)" "https://obadasemary.github.io/sakina/appcast.xml"
[[ -n "$(plist_value SUPublicEDKey)" ]] || fail "SUPublicEDKey is missing"

codesign --verify --deep --strict "$APP" || fail "The code signature is not valid"

COUNT=0
while IFS= read -r -d '' FILE; do
  [[ "$(file -b "$FILE")" == *Mach-O* ]] || continue
  COUNT=$((COUNT + 1))
  NAME="${FILE#"$APP"/}"
  DETAILS="$(codesign -dvv "$FILE" 2>&1 || true)"
  ENTITLEMENTS="$(codesign -d --entitlements - --xml "$FILE" 2>/dev/null || true)"
  ARCHITECTURES="$(lipo -archs "$FILE")"

  [[ "$DETAILS" == *"Authority=Developer ID Application"* ]] || fail "$NAME is not signed with a Developer ID"
  [[ "$DETAILS" == *"TeamIdentifier=$TEAM_ID"* ]] || fail "$NAME is not signed by team $TEAM_ID"
  [[ "$DETAILS" == *"Timestamp="* ]] || fail "$NAME has no secure timestamp"
  [[ "$DETAILS" =~ flags=[^\ ]*runtime ]] || fail "$NAME has no hardened runtime"
  [[ "$ENTITLEMENTS" != *"com.apple.security.get-task-allow"* ]] || fail "$NAME allows debugging"
  [[ "$ARCHITECTURES" == *arm64* && "$ARCHITECTURES" == *x86_64* ]] || fail "$NAME is not universal ($ARCHITECTURES)"
done < <(find "$APP" -type f -print0)

[[ "$COUNT" -gt 0 ]] || fail "No executables found in $APP"
[[ "$FAILED" -eq 0 ]] || exit 1
echo "Verified $COUNT executables in $(basename "$APP") $VERSION ($BUILD_NUMBER)"

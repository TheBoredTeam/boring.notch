#!/usr/bin/env bash
set -euo pipefail

VERSION="${1:?Usage: appcast.sh <version> <build number> <folder with Sakina.dmg> <current feed> <release notes>}"
BUILD_NUMBER="${2:?Build number required}"
OUTPUT="$(cd "${3:?Folder with Sakina.dmg required}" && pwd)"
CURRENT_FEED="${4:?Current feed required}"
NOTES="${5:?Release notes required}"
GENERATE_APPCAST="${GENERATE_APPCAST:?Path to generate_appcast required}"
DOWNLOAD_BASE="${DOWNLOAD_BASE:-https://github.com/obadasemary/sakina/releases/download/v$VERSION}"
SCRIPTS="$(cd "$(dirname "$0")" && pwd)"

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

cp "$OUTPUT/Sakina.dmg" "$WORK/Sakina.dmg"
cp "$CURRENT_FEED" "$WORK/appcast.xml"
cp "$NOTES" "$WORK/Sakina.md"

OPTIONS=(--download-url-prefix "$DOWNLOAD_BASE/" --embed-release-notes --maximum-deltas 0)
if [[ -n "${SPARKLE_PRIVATE_KEY:-}" ]]; then
  printf '%s' "$SPARKLE_PRIVATE_KEY" | "$GENERATE_APPCAST" --ed-key-file - "${OPTIONS[@]}" "$WORK"
else
  "$GENERATE_APPCAST" --account "${SPARKLE_ACCOUNT:-sakina}" "${OPTIONS[@]}" "$WORK"
fi

SIGNATURE="$(python3 "$SCRIPTS/feed.py" signature "$WORK/appcast.xml" "$VERSION" "$BUILD_NUMBER" \
  "$DOWNLOAD_BASE/Sakina.dmg" "$(stat -f %z "$OUTPUT/Sakina.dmg")")"
PUBLIC_KEY="$(/usr/libexec/PlistBuddy -c 'Print :SUPublicEDKey' "$OUTPUT/export/Sakina.app/Contents/Info.plist")"
xcrun swift "$SCRIPTS/verify_signature.swift" "$OUTPUT/Sakina.dmg" "$PUBLIC_KEY" "$SIGNATURE"

cp "$WORK/appcast.xml" "$OUTPUT/appcast.xml"
echo "Ready: $OUTPUT/appcast.xml"

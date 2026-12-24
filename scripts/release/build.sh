#!/usr/bin/env bash
set -euo pipefail

VERSION="${1:?Usage: build.sh <version> <build number> <output folder>}"
BUILD_NUMBER="${2:?Build number required}"
mkdir -p "${3:?Output folder required}"
OUTPUT="$(cd "$3" && pwd)"

[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "Invalid version: $VERSION" >&2; exit 1; }
[[ "$BUILD_NUMBER" =~ ^[1-9][0-9]*$ ]] || { echo "Invalid build number: $BUILD_NUMBER" >&2; exit 1; }

cd "$(dirname "$0")/../.."

TEAM_ID="${TEAM_ID:-KM569NM77P}"
SIGNING_IDENTITY="${SIGNING_IDENTITY:-}"
DERIVED_DATA="${DERIVED_DATA:-$OUTPUT/DerivedData}"
ARCHIVE="$OUTPUT/Sakina.xcarchive"
APP="$OUTPUT/export/Sakina.app"
DMG="$OUTPUT/Sakina.dmg"

rm -rf "$ARCHIVE" "$OUTPUT/export" "$DMG"

if [[ -n "$SIGNING_IDENTITY" ]]; then
  ARCHIVE_SIGNING=(CODE_SIGN_STYLE=Manual "CODE_SIGN_IDENTITY=$SIGNING_IDENTITY")
  PROVISIONING=()
  STYLE=manual
else
  ARCHIVE_SIGNING=(CODE_SIGN_STYLE=Automatic "CODE_SIGN_IDENTITY=Apple Development")
  PROVISIONING=(-allowProvisioningUpdates)
  STYLE=automatic
fi

xcodebuild archive \
  -project boringNotch.xcodeproj \
  -scheme boringNotch \
  -configuration Release \
  -destination "generic/platform=macOS" \
  -archivePath "$ARCHIVE" \
  -derivedDataPath "$DERIVED_DATA" \
  -onlyUsePackageVersionsFromResolvedFile \
  ${PROVISIONING[@]+"${PROVISIONING[@]}"} \
  "${ARCHIVE_SIGNING[@]}" \
  DEVELOPMENT_TEAM="$TEAM_ID" \
  ENABLE_HARDENED_RUNTIME=YES \
  ONLY_ACTIVE_ARCH=NO \
  MARKETING_VERSION="$VERSION" \
  CURRENT_PROJECT_VERSION="$BUILD_NUMBER"

codesign --force --sign - --options runtime \
  "$ARCHIVE/Products/Applications/Sakina.app/Contents/Resources/MediaRemoteAdapterTestClient"

OPTIONS="$OUTPUT/ExportOptions.plist"
rm -f "$OPTIONS"
plutil -create xml1 "$OPTIONS"
plutil -insert method -string developer-id "$OPTIONS"
plutil -insert teamID -string "$TEAM_ID" "$OPTIONS"
plutil -insert signingStyle -string "$STYLE" "$OPTIONS"
if [[ -n "$SIGNING_IDENTITY" ]]; then
  plutil -insert signingCertificate -string "$SIGNING_IDENTITY" "$OPTIONS"
fi

xcodebuild -exportArchive \
  -archivePath "$ARCHIVE" \
  -exportPath "$OUTPUT/export" \
  -exportOptionsPlist "$OPTIONS" \
  ${PROVISIONING[@]+"${PROVISIONING[@]}"}

scripts/release/verify.sh "$APP" "$VERSION" "$BUILD_NUMBER"
scripts/release/notarize.sh "$APP"

Configuration/dmg/create_dmg.sh "$APP" "$DMG" "Sakina $VERSION"
if [[ -n "$SIGNING_IDENTITY" ]]; then
  codesign --force --sign "$SIGNING_IDENTITY" --timestamp "$DMG"
fi
scripts/release/notarize.sh "$DMG"

if [[ -n "$SIGNING_IDENTITY" ]]; then
  spctl --assess --type open --context context:primary-signature --verbose=2 "$DMG"
fi
spctl --assess --type execute --verbose=2 "$APP"
echo "Ready: $DMG"

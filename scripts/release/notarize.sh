#!/usr/bin/env bash
set -euo pipefail

TARGET="${1:?Usage: notarize.sh <Sakina.app | Sakina.dmg>}"
TEAM_ID="${TEAM_ID:-KM569NM77P}"

if [[ -n "${NOTARY_PROFILE:-}" ]]; then
  CREDENTIALS=(--keychain-profile "$NOTARY_PROFILE")
elif [[ -n "${APPLE_ID:-}" && -n "${APPLE_APP_PASSWORD:-}" ]]; then
  CREDENTIALS=(--apple-id "$APPLE_ID" --password "$APPLE_APP_PASSWORD" --team-id "$TEAM_ID")
else
  echo "Set NOTARY_PROFILE, or APPLE_ID and APPLE_APP_PASSWORD." >&2
  exit 1
fi

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

UPLOAD="$TARGET"
if [[ -d "$TARGET" ]]; then
  UPLOAD="$WORK/$(basename "$TARGET").zip"
  ditto -c -k --keepParent "$TARGET" "$UPLOAD"
fi

xcrun notarytool submit "$UPLOAD" "${CREDENTIALS[@]}" --wait --timeout 60m \
  --output-format json > "$WORK/result.json" || true

STATUS="$(plutil -extract status raw -o - "$WORK/result.json" 2>/dev/null || true)"
SUBMISSION="$(plutil -extract id raw -o - "$WORK/result.json" 2>/dev/null || true)"
echo "Notarization of $(basename "$TARGET"): ${STATUS:-no result} (${SUBMISSION:-no id})"

if [[ "$STATUS" != "Accepted" ]]; then
  cat "$WORK/result.json" >&2
  if [[ -n "$SUBMISSION" ]]; then
    xcrun notarytool log "$SUBMISSION" "${CREDENTIALS[@]}" >&2 || true
  fi
  exit 1
fi

xcrun stapler staple "$TARGET"
xcrun stapler validate "$TARGET"

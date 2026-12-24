#!/usr/bin/env bash
set -euo pipefail

VERSION="${1:?Usage: publish.sh <version> <folder with Sakina.dmg and appcast.xml> <release notes>}"
OUTPUT="$(cd "${2:?Release folder required}" && pwd)"
NOTES="${3:?Release notes required}"
REPO="obadasemary/sakina"
TAG="v$VERSION"
DOWNLOAD_URL="https://github.com/$REPO/releases/download/$TAG/Sakina.dmg"
SCRIPTS="$(cd "$(dirname "$0")" && pwd)"
FEED_URL="https://obadasemary.github.io/sakina/appcast.xml"

for FILE in "$OUTPUT/Sakina.dmg" "$OUTPUT/appcast.xml" "$NOTES"; do
  [[ -s "$FILE" ]] || { echo "Missing file: $FILE" >&2; exit 1; }
done

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

if gh release view "$TAG" --repo "$REPO" >/dev/null 2>&1; then
  echo "Release $TAG already exists, finishing it"
  if ! gh release view "$TAG" --repo "$REPO" --json assets --jq '.assets[].name' | grep -qx "Sakina.dmg"; then
    gh release upload "$TAG" "$OUTPUT/Sakina.dmg" --repo "$REPO"
  fi
  gh release download "$TAG" --repo "$REPO" --pattern "Sakina.dmg" --dir "$WORK/draft"
  cmp "$OUTPUT/Sakina.dmg" "$WORK/draft/Sakina.dmg"
  gh release edit "$TAG" --repo "$REPO" --draft=false
else
  gh release create "$TAG" "$OUTPUT/Sakina.dmg" --repo "$REPO" --verify-tag \
    --title "Sakina $VERSION" --notes-file "$NOTES"
fi

curl --fail --silent --show-error --location --retry 5 --retry-all-errors --retry-delay 5 \
  -o "$WORK/Sakina.dmg" "$DOWNLOAD_URL"
cmp "$OUTPUT/Sakina.dmg" "$WORK/Sakina.dmg"

git clone --quiet --depth 1 --branch gh-pages "https://github.com/$REPO.git" "$WORK/pages"
cd "$WORK/pages"
FEED="$(python3 "$SCRIPTS/feed.py" choose appcast.xml "$OUTPUT/appcast.xml" "$VERSION")"
if [[ "$FEED" == "new" ]]; then
  cp "$OUTPUT/appcast.xml" appcast.xml
fi
if [[ -n "$(git status --porcelain)" ]]; then
  git add appcast.xml
  git -c user.name="${GIT_AUTHOR_NAME:-github-actions[bot]}" \
    -c user.email="${GIT_AUTHOR_EMAIL:-41898282+github-actions[bot]@users.noreply.github.com}" \
    commit --quiet -m "Offer Sakina $VERSION as an update" \
    -m "Sakina reads this feed to find new versions, so installed copies are offered $VERSION."
  git push --quiet origin gh-pages
fi
gh api --method POST "repos/$REPO/pages/builds" --silent

for _ in $(seq 60); do
  if curl --fail --silent --location -o "$WORK/live.xml" "$FEED_URL" \
    && cmp -s "$WORK/live.xml" appcast.xml; then
    echo "Published Sakina $VERSION: $FEED_URL"
    exit 0
  fi
  sleep 15
done
echo "The release is public, but $FEED_URL does not show it yet" >&2
exit 1

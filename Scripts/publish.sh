#!/bin/bash
# Publishes the release Scripts/release.sh left in dist/ as a GitHub release, then downloads it the
# way people and installed copies do, and checks it is the same file.
#
# A published version is never overwritten: bump VERSION and cut a new release instead.
#
# Usage: Scripts/release.sh, then Scripts/publish.sh
#        Scripts/publish.sh --check   runs the checks before uploading, and uploads nothing
set -euo pipefail
cd "$(dirname "$0")/.."

CHECK_ONLY=0
case "${1:-}" in
    "") ;;
    --check) CHECK_ONLY=1 ;;
    *) echo "usage: Scripts/publish.sh [--check]" >&2; exit 2 ;;
esac

VERSION="$(tr -d '[:space:]' < VERSION)"
TAG="v$VERSION"
ZIP="dist/TokenTracker-$VERSION.zip"
SOURCE="dist/TokenTracker-$VERSION.source"

step() { printf '\n== %s\n' "$1"; }
fail() { echo "publish: $1" >&2; exit 1; }
sha() { shasum -a 256 "$1" | cut -d' ' -f1; }

step "Checking $ZIP"
for file in "$ZIP" "$ZIP.sha256" "$SOURCE"; do
    [ -f "$file" ] || fail "$file is missing. Run Scripts/release.sh first."
done
SUM="$(sha "$ZIP")"
[ "$SUM" = "$(cut -d' ' -f1 "$ZIP.sha256")" ] || fail "$ZIP doesn't match its checksum. Cut the release again."
{ read -r COMMIT; read -r REPO; } < "$SOURCE"
NOTES="$(Scripts/release-notes.sh)"
[ -n "$NOTES" ] || fail "CHANGELOG.md has no \"## $VERSION\" section."
gh auth status >/dev/null 2>&1 || fail "sign in to GitHub first: gh auth login"
# Listed rather than viewed, so that a network error stops here instead of looking like "not published".
TAGS="$(gh release list --repo "$REPO" --limit 1000 --json tagName --jq '.[].tagName')" || fail "couldn't list the releases of $REPO."
if grep -qxF "$TAG" <<<"$TAGS"; then fail "$TAG is already published. Bump VERSION and cut a new release."; fi
echo "  $TAG, built from ${COMMIT:0:7}, is ready for $REPO"

if [ "$CHECK_ONLY" = 1 ]; then
    step "Check only. Nothing was uploaded."
    exit 0
fi

TMP="$(mktemp -d "${TMPDIR:-/tmp}/tokentracker-publish.XXXXXX")"
trap 'rm -rf "$TMP"' EXIT

step "Publishing $TAG"
# The second copy has the same name in every release, so the download link never changes.
cp "$ZIP" "$TMP/TokenTracker.zip"
gh release create "$TAG" "$ZIP" "$ZIP.sha256" "$TMP/TokenTracker.zip" --repo "$REPO" --target "$COMMIT" \
    --latest --title "Token Tracker $VERSION" --notes "$NOTES"

step "Checking what people get"
LATEST="https://github.com/$REPO/releases/latest/download"
for name in "TokenTracker.zip" "TokenTracker-$VERSION.zip"; do
    tries=0
    until curl -fsSL -o "$TMP/download.zip" "$LATEST/$name" && [ "$(sha "$TMP/download.zip")" = "$SUM" ]; do
        tries=$((tries + 1))
        [ "$tries" -lt 12 ] || fail "$TAG is published, but $LATEST/$name isn't the file in dist/."
        echo "  not the new file yet; trying again in 10 seconds"
        sleep 10
    done
    echo "  $name: SHA-256 matches"
done

step "Token Tracker $VERSION is published."
echo "  Download: $LATEST/TokenTracker.zip"
echo "  Installed copies find it within a day, or right away with Settings > Check Now."

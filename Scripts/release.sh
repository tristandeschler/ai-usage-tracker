#!/bin/bash
# Cuts a release of Token Tracker: build, sign with Developer ID, notarize, staple and zip into dist/.
# Nothing is uploaded here; Scripts/publish.sh does that.
#
# Signing and notarization go through the Apple account Xcode is signed in to, with the team and
# bundle ID prefix from Config/Local.xcconfig.
#
# Usage: bump VERSION, add its section to CHANGELOG.md, merge, then Scripts/release.sh on main
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="$(tr -d '[:space:]' < VERSION)"
# Built outside the repo: in a folder iCloud syncs (Desktop, Documents), Finder attributes get added
# to the app and its signature no longer passes a strict check.
BUILD="${TMPDIR:-/tmp}/tokentracker-release"
ARCHIVE="$BUILD/TokenTracker.xcarchive"
ZIP="dist/TokenTracker-$VERSION.zip"

step() { printf '\n== %s\n' "$1"; }
fail() { echo "release: $1" >&2; exit 1; }

# --- Everything a release needs, checked before the long build.
[ -z "$(git status --porcelain)" ] || fail "commit or discard your changes first."
git fetch -q origin main
COMMIT="$(git rev-parse HEAD)"
[ "$COMMIT" = "$(git rev-parse origin/main)" ] || fail "check out the latest main first."
[ -n "$(Scripts/release-notes.sh)" ] || fail "CHANGELOG.md has no \"## $VERSION\" section."
[ ! -e "$ZIP" ] || fail "$ZIP already exists. Bump VERSION, or delete it to cut $VERSION again."
[ -f Config/Local.xcconfig ] || fail "Config/Local.xcconfig is missing (copy Local.xcconfig.example)."

# Find Xcode even when xcode-select points at the Command Line Tools.
if [ -z "${DEVELOPER_DIR:-}" ] && [[ "$(xcode-select -p 2>/dev/null)" != *.app/* ]]; then
    export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi
xcodebuild -version >/dev/null || fail "Xcode isn't available."

Scripts/project.sh --quiet
rm -rf "$BUILD"
mkdir -p "$BUILD" dist

step "Archiving Token Tracker $VERSION"
xcodebuild archive -project TokenTracker.xcodeproj -scheme TokenTrackerMac -configuration Release \
    -destination 'generic/platform=macOS' -archivePath "$ARCHIVE" -allowProvisioningUpdates -quiet

step "Signing with Developer ID and sending it to Apple's notary service"
xcodebuild -exportArchive -archivePath "$ARCHIVE" -exportOptionsPlist Scripts/ExportOptions.plist \
    -exportPath "$BUILD/submitted" -allowProvisioningUpdates -quiet

step "Waiting for Apple to notarize it (usually a few minutes)"
LOG="$BUILD/notarize.log"
for attempt in $(seq 1 60); do
    if xcodebuild -exportNotarizedApp -archivePath "$ARCHIVE" -exportPath "$BUILD/notarized" >"$LOG" 2>&1; then
        break
    fi
    if grep -qiE "invalid|rejected" "$LOG"; then cat "$LOG" >&2; fail "Apple refused to notarize the app (above)."; fi
    [ "$attempt" != 60 ] || { cat "$LOG" >&2; fail "not notarized after 30 minutes; the last answer is above."; }
    sleep 30
done

step "Checking the app"
APP="$BUILD/notarized/Token Tracker.app"
xcrun stapler validate "$APP"
codesign --verify --deep --strict "$APP"
spctl --assess --type execute --verbose "$APP"
plist_value() { /usr/libexec/PlistBuddy -c "Print :$1" "$APP/Contents/Info.plist"; }
# Installed copies compare this number, and refuse an update with another bundle ID.
[ "$(plist_value CFBundleShortVersionString)" = "$VERSION" ] || fail "the app doesn't say it is version $VERSION."
case "$(plist_value CFBundleIdentifier)" in com.example.*) fail "set TT_BUNDLE_PREFIX in Config/Local.xcconfig." ;; esac
REPO="$(plist_value TTUpdateRepository)"

step "Zipping"
# Written under a temporary name, so a zip in dist/ is always a finished one.
ditto -c -k --keepParent "$APP" "$BUILD/release.zip"
# What publish.sh needs to know about this build.
printf '%s\n%s\n' "$COMMIT" "$REPO" > "dist/TokenTracker-$VERSION.source"
printf '%s  %s\n' "$(shasum -a 256 "$BUILD/release.zip" | cut -d' ' -f1)" "$(basename "$ZIP")" > "$ZIP.sha256"
mv "$BUILD/release.zip" "$ZIP"

step "Done. Nothing was uploaded; run Scripts/publish.sh to publish."
echo "  $ZIP"

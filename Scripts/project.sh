#!/bin/bash
# Generates TokenTracker.xcodeproj. The version comes from the VERSION file, and nowhere else.
set -euo pipefail
cd "$(dirname "$0")/.."

TT_VERSION="$(tr -d '[:space:]' < VERSION)"
[[ "$TT_VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "VERSION must look like 1.2.3, not \"$TT_VERSION\"." >&2; exit 1; }
# A whole number that always goes up (0.2.1 -> 201), as earlier releases used build numbers 1 and 2.
TT_BUILD="$(awk -F. '{ print $1 * 10000 + $2 * 100 + $3 }' <<<"$TT_VERSION")"
export TT_VERSION TT_BUILD
xcodegen generate "$@"

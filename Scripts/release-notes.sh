#!/bin/bash
# Prints the CHANGELOG.md section for the version in VERSION.
set -euo pipefail
cd "$(dirname "$0")/.."
awk -v heading="## $(tr -d '[:space:]' < VERSION)" '
    /^## / { inside = ($0 == heading); next }
    inside && (NF || started) { started = 1; print }
' CHANGELOG.md

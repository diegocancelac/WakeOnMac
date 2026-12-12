#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Packs dist/WakeOnMac.app into a DMG with the usual window: the app next
# to a link to /Applications. Requires create-dmg (brew install create-dmg).
#
# Environment:
#   DMG_NAME   file name without extension (default WakeOnMac)
#   OUT_DIR    folder holding WakeOnMac.app (default dist)
#   MAX_BYTES  fail if the DMG is larger (default 5 MiB)
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT_DIR="${OUT_DIR:-$ROOT/dist}"
DMG="$OUT_DIR/${DMG_NAME:-WakeOnMac}.dmg"
APP="$OUT_DIR/WakeOnMac.app"
MAX_BYTES="${MAX_BYTES:-5242880}"

[[ -d "$APP" ]] || { echo "missing $APP, run scripts/build-app.sh first" >&2; exit 1; }

STAGING="$(mktemp -d)"
trap 'rm -rf "$STAGING"' EXIT
cp -R "$APP" "$STAGING/"

create() {
    rm -f "$DMG"
    create-dmg \
        --volname "WakeOnMac" \
        --volicon "$APP/Contents/Resources/AppIcon.icns" \
        --window-pos 200 120 \
        --window-size 540 360 \
        --icon-size 128 \
        --icon "WakeOnMac.app" 140 170 \
        --hide-extension "WakeOnMac.app" \
        --app-drop-link 400 170 \
        "$@" \
        "$DMG" "$STAGING"
}

# Laying out the window drives Finder through AppleScript, which sometimes
# times out on CI machines. Retry, then fall back to a DMG without layout.
built=false
for attempt in 1 2; do
    if create; then built=true; break; fi
    echo "create-dmg failed (attempt $attempt), retrying" >&2
done
if ! $built; then
    echo "::warning::Building the DMG without the Finder window layout" >&2
    create --skip-jenkins
fi

hdiutil verify "$DMG"

size=$(stat -f %z "$DMG")
echo "==> $DMG: $size bytes"
if (( size > MAX_BYTES )); then
    echo "DMG is larger than $MAX_BYTES bytes" >&2
    exit 1
fi

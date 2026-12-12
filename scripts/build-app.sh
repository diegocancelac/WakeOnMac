#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Builds dist/WakeOnMac.app: a universal (arm64 + x86_64) release binary,
# Info.plist, the .icns icon, the .lproj localizations, and an ad-hoc
# signature. Runs on macOS with Xcode.
#
# Environment:
#   VERSION       CFBundleShortVersionString, e.g. 1.0.0 (default 0.0.0)
#   BUILD_NUMBER  CFBundleVersion (default 1)
#   OUT_DIR       output folder (default dist)
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
VERSION="${VERSION:-0.0.0}"
BUILD_NUMBER="${BUILD_NUMBER:-1}"
OUT_DIR="${OUT_DIR:-$ROOT/dist}"
APP="$OUT_DIR/WakeOnMac.app"
ARCH_FLAGS=(--arch arm64 --arch x86_64)

if [[ ! "$VERSION" =~ ^[0-9]+(\.[0-9]+){0,2}$ ]]; then
    echo "VERSION must look like 1, 1.2 or 1.2.3, got '$VERSION'" >&2
    exit 1
fi
if [[ ! "$BUILD_NUMBER" =~ ^[0-9]+(\.[0-9]+){0,2}$ ]]; then
    echo "BUILD_NUMBER must be numeric, got '$BUILD_NUMBER'" >&2
    exit 1
fi

cd "$ROOT"

echo "==> Building universal release binary"
swift build -c release "${ARCH_FLAGS[@]}" --product WakeOnMac
BINARY="$(swift build -c release "${ARCH_FLAGS[@]}" --show-bin-path)/WakeOnMac"
ARCHS="$(lipo -archs "$BINARY")"
echo "    architectures: $ARCHS"
for arch in arm64 x86_64; do
    [[ " $ARCHS " == *" $arch "* ]] || { echo "missing architecture $arch" >&2; exit 1; }
done

echo "==> Assembling $APP"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BINARY" "$APP/Contents/MacOS/WakeOnMac"
strip -S -x "$APP/Contents/MacOS/WakeOnMac"

sed -e "s/__VERSION__/$VERSION/" -e "s/__BUILD__/$BUILD_NUMBER/" \
    "$ROOT/Packaging/Info.plist" > "$APP/Contents/Info.plist"
plutil -lint "$APP/Contents/Info.plist"
printf 'APPL????' > "$APP/Contents/PkgInfo"

for lproj in "$ROOT"/Resources/*.lproj; do
    cp -R "$lproj" "$APP/Contents/Resources/"
done

echo "==> Generating AppIcon.icns"
ICONSET="$(mktemp -d)/AppIcon.iconset"
mkdir -p "$ICONSET"
SOURCE_ICON="$ROOT/Resources/AppIcon.png"
for size in 16 32 128 256 512; do
    sips -z "$size" "$size" "$SOURCE_ICON" --out "$ICONSET/icon_${size}x${size}.png" >/dev/null
    double=$((size * 2))
    sips -z "$double" "$double" "$SOURCE_ICON" --out "$ICONSET/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil --convert icns "$ICONSET" --output "$APP/Contents/Resources/AppIcon.icns"
rm -rf "$(dirname "$ICONSET")"

echo "==> Signing ad hoc"
codesign --force --sign - --timestamp=none "$APP"
codesign --verify --strict --verbose=2 "$APP"

echo "==> Done: $APP ($(du -sh "$APP" | cut -f1))"

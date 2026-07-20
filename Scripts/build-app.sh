#!/bin/zsh
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BUILD_DIR="$ROOT/.build"
APP="$ROOT/dist/ToneGuard.app"

# `--show-bin-path` only reports a location; it does not compile. Build first so
# every packaged app contains the current Swift sources rather than a stale binary.
swift build --package-path "$ROOT" --scratch-path "$BUILD_DIR"
BIN="$(swift build --package-path "$ROOT" --scratch-path "$BUILD_DIR" --show-bin-path)/ToneGuard"

if [[ ! -f "$ROOT/Resources/AppIcon.icns" ]]; then
  swift "$ROOT/Scripts/make-icon.swift" "$ROOT"
  iconutil -c icns "$ROOT/Resources/AppIcon.iconset" -o "$ROOT/Resources/AppIcon.icns"
  rm -rf "$ROOT/Resources/AppIcon.iconset"
fi

# Preserve the bundle directory between builds. TCC associates Accessibility
# approval with this installed app location as well as its code requirement.
mkdir -p "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/ToneGuard"
cp "$ROOT/Resources/Info.plist" "$APP/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion $(date +%Y%m%d%H%M%S)" "$APP/Contents/Info.plist"
if [[ -f "$ROOT/Resources/AppIcon.icns" ]]; then
  cp "$ROOT/Resources/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
fi

# System-wide Accessibility is not compatible with the restrictive App Sandbox.
# Use a stable local designated requirement so TCC recognizes development rebuilds
# as the same Accessibility client. Release builds should use Developer ID signing.
codesign --force --sign - -r='designated => identifier "com.vivekjain.toneguard"' "$APP"

echo "Built $APP"
echo "Open the .app (not swift run) to grant accessibility access to ToneGuard."

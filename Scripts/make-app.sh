#!/bin/bash
# Builds Pillar.app (ad-hoc signed, macOS only) into ./build.
# Usage: Scripts/make-app.sh [debug|release]
# Set PILLAR_SIGN_IDENTITY to a codesigning identity (e.g. "Apple Development: ...") so macOS privacy
# permissions (Accessibility, Automation, Calendars) survive rebuilds. Defaults to ad-hoc ("-").
# Set PILLAR_VERSION (for example 0.2.0) to stamp the app's version.
set -euo pipefail
CONFIG="${1:-release}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SCRATCH="${PILLAR_SCRATCH:-$HOME/.cache/pillar-build}"
cd "$ROOT"
swift build -c "$CONFIG" --scratch-path "$SCRATCH"
APP="$ROOT/build/Pillar.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$SCRATCH/$CONFIG/Pillar" "$APP/Contents/MacOS/Pillar"
cp Resources/Info.plist "$APP/Contents/Info.plist"
# Release builds stamp the version (for example 0.2.0 from the tag v0.2.0) into the bundle's copy of Info.plist.
if [ -n "${PILLAR_VERSION:-}" ]; then
  /usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString ${PILLAR_VERSION}" "$APP/Contents/Info.plist"
  /usr/libexec/PlistBuddy -c "Set :CFBundleVersion ${PILLAR_BUILD:-${PILLAR_VERSION}}" "$APP/Contents/Info.plist"
fi
cp Resources/AppIcon.icns Resources/MenuBarIcon.png "Resources/MenuBarIcon@2x.png" "$APP/Contents/Resources/"
# String tables (English source + French); the app switches language at runtime.
for lang in en fr; do mkdir -p "$APP/Contents/Resources/$lang.lproj"; cp "Resources/$lang.lproj/Localizable.strings" "$APP/Contents/Resources/$lang.lproj/"; done
xattr -cr "$APP" 2>/dev/null || true
codesign --force --sign "${PILLAR_SIGN_IDENTITY:--}" "$APP"
echo "Built $APP"

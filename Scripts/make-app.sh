#!/bin/bash
# Builds Pillar.app (ad-hoc signed, macOS only) into ./build.
# Usage: Scripts/make-app.sh [debug|release]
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
xattr -cr "$APP" 2>/dev/null || true
codesign --force --sign - "$APP"
echo "Built $APP"

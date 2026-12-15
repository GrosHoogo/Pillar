#!/bin/bash
# Builds build/Pillar-<version>.dmg: Pillar.app plus an Applications shortcut to drag it onto.
# Usage: Scripts/make-dmg.sh [version]      (version defaults to $PILLAR_VERSION, then "dev")
# Set PILLAR_SKIP_BUILD=1 to package an existing build/Pillar.app.
#
# The app is signed with $PILLAR_SIGN_IDENTITY, or ad-hoc when it is unset. An ad-hoc or Apple Development signature is NOT
# a Developer ID signature and the DMG is NOT notarized: macOS Gatekeeper will ask the user to confirm the first launch
# (right-click > Open). Developer ID signing and notarization need an Apple Developer account; see docs/RELEASING.md.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
VERSION="${1:-${PILLAR_VERSION:-dev}}"
VERSION="${VERSION#v}"
cd "$ROOT"

if [ "${PILLAR_SKIP_BUILD:-0}" != "1" ]; then
  if [ "$VERSION" != "dev" ]; then export PILLAR_VERSION="$VERSION"; fi
  Scripts/make-app.sh release
fi
[ -d build/Pillar.app ] || { echo "build/Pillar.app is missing" >&2; exit 1; }

OUT="$ROOT/build/Pillar-$VERSION.dmg"
STAGE="$(mktemp -d "${TMPDIR:-/tmp}/pillar-dmg.XXXXXX")"
trap 'rm -rf "$STAGE"' EXIT
ditto build/Pillar.app "$STAGE/Pillar.app"
ln -s /Applications "$STAGE/Applications"
cat > "$STAGE/Read me first.txt" <<'TXT'
Pillar
Everything, in one little space.

Install: drag Pillar.app onto the Applications shortcut.

First launch: this build is not notarized by Apple, so macOS asks you to confirm it once.
Right-click Pillar in Applications, choose Open, then click Open. If macOS still refuses:
System Settings > Privacy & Security > scroll down > "Open Anyway".

Pillar asks for a permission only when a feature needs it. Nothing is sent anywhere unless you turn an online feature on.
https://github.com/GrosHoogo/Pillar
TXT

rm -f "$OUT"
hdiutil create -volname "Pillar" -srcfolder "$STAGE" -fs HFS+ -format UDZO -imagekey zlib-level=9 -ov "$OUT" >/dev/null
hdiutil verify "$OUT" >/dev/null
echo "Built $OUT ($(du -h "$OUT" | cut -f1))"
shasum -a 256 "$OUT" | sed "s#$ROOT/##"

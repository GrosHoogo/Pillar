#!/bin/bash
# Regenerates docs/media (banner, hero, stills, tour GIF) from the real SwiftUI views with fictional demo data.
# Debug build only. Needs: Pillow, numpy, ffmpeg. Uses a scratch build path outside iCloud-synced folders.
set -euo pipefail
cd "$(dirname "$0")/.."
SCRATCH="${PILLAR_SCRATCH:-$HOME/.cache/pillar-build}"
SCENES="$(mktemp -d)"
swift build --scratch-path "$SCRATCH" >/dev/null
BIN="$(swift build --scratch-path "$SCRATCH" --show-bin-path)/Pillar"
"$BIN" --snapshot-scenes "$SCENES" >/dev/null 2>&1 &
PID=$!
for _ in $(seq 1 90); do [ -f "$SCENES/french.png" ] && break; sleep 1; done
sleep 1; kill "$PID" 2>/dev/null || true
python3 -I Scripts/readme_media.py "$SCENES" docs/media
rm -rf "$SCENES"

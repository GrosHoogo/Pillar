#!/bin/bash
# Build + test using a scratch path outside iCloud-synced folders (avoids codesign xattr errors).
set -euo pipefail
cd "$(dirname "$0")/.."
SCRATCH="${PILLAR_SCRATCH:-$HOME/.cache/pillar-build}"
swift build --scratch-path "$SCRATCH" 2>&1 | grep -E "error|warning:|Build complete" || true
swift test --scratch-path "$SCRATCH" 2>&1 | grep -E "error:|failed|Executed .* tests" | tail -4

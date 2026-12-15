<p align="center">
  <img src="Resources/Brand/logo.png" width="128" alt="Pillar logo">
</p>

<h1 align="center">Pillar</h1>
<p align="center"><em>Everything, in one little space.</em></p>

A native, privacy-first Dynamic Island experience for macOS, built with Swift, SwiftUI and AppKit.

> **Status:** early development. See [FEATURE_STATUS.md](FEATURE_STATUS.md) for what really works today.

## Requirements
- **macOS only** — Pillar is built exclusively for the Mac (no iOS/iPadOS/Windows/Linux versions planned)
- macOS 14 or later
- Xcode 16+ / Swift 6 toolchain

## What works today
Battery & volume HUDs, Now Playing (Music/Spotify), timers & Pomodoro, command palette (⌃⌥K), opt-in clipboard history and download alerts, a local developer API, and Claude Code token usage. See [FEATURE_STATUS.md](FEATURE_STATUS.md) for the honest, per-feature status and [PRIVACY.md](PRIVACY.md) for what each feature reads.

## Build & run
```bash
swift build
swift run Pillar
swift test

# Build a runnable Pillar.app (ad-hoc signed) into ./build
Scripts/make-app.sh
```

## License
MIT — see [LICENSE](LICENSE).

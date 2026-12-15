<p align="center">
  <img src="docs/media/banner.png" alt="Pillar — Everything, in one little space." width="100%">
</p>

<p align="center">
  <a href="https://github.com/GrosHoogo/Pillar/actions/workflows/ci.yml"><img src="https://github.com/GrosHoogo/Pillar/actions/workflows/ci.yml/badge.svg" alt="CI"></a>
  <img src="https://img.shields.io/badge/macOS-14%2B-000000?logo=apple&logoColor=white" alt="macOS 14+">
  <img src="https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white" alt="Swift 6">
  <img src="https://img.shields.io/badge/dependencies-0-brightgreen" alt="Zero dependencies">
  <img src="https://img.shields.io/badge/telemetry-none-blue" alt="No telemetry">
  <a href="https://github.com/GrosHoogo/Pillar/actions/workflows/windows.yml"><img src="https://github.com/GrosHoogo/Pillar/actions/workflows/windows.yml/badge.svg" alt="Windows CI"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-lightgrey" alt="MIT"></a>
</p>

<h3 align="center">Your Mac's notch, finally useful.</h3>

<p align="center">
  Pillar turns the top of your screen into a fast, glassy, native control center:
  music with synced lyrics, clipboard history, timers, weather, your calendar and your Claude limits — one hover away.
</p>

<p align="center">
  <img src="docs/media/tour.gif" alt="Pillar tour: dashboard, music with synced lyrics, clipboard history and themes" width="760">
</p>

<p align="center"><sub>
  Every image on this page is rendered from Pillar's real SwiftUI views with fictional sample data
  (<code>Scripts/make-readme-media.sh</code>). They are not screen recordings, and none of them shows anyone's real data.
</sub></p>

## Why Pillar?

- **Truly native.** Swift 6, SwiftUI and AppKit. No Electron, no web view, no third-party packages (`Package.swift` declares zero dependencies). It was observed at **0.0 % CPU** while idle; it is event-driven, with no background polling except a 0.5 s pasteboard check while clipboard history is on.
- **Looks like it belongs on your Mac.** Liquid Glass surfaces through Apple's own `glassEffect` on macOS 26+, with a translucent-material fallback on macOS 14–15. Six themes, spring animations, Reduce Motion support.
- **Hover to open, move away to close.** A non-activating panel: it never steals keyboard focus and never blocks what you are doing. It hugs the notch on MacBooks and takes a "pill" shape on Macs without one.
- **Private by design.** No account, no analytics, no telemetry. Every network feature is documented in [PRIVACY.md](PRIVACY.md), and the ones that send anything about you are **off by default**.
- **Honest.** [FEATURE_STATUS.md](FEATURE_STATUS.md) lists what is verified, what is partial and what is impossible with public APIs. No fake buttons, no invented numbers.
- **Modular.** Every feature is an independent module you can switch on or off, built on a UI-free core covered by 117 unit tests.

## What's inside

<table>
<tr>
<td width="50%" valign="top">

### 🎵 Music, with lyrics
Apple Music and Spotify: artwork, progress, play/pause/skip, and a small popup when playback starts. **Synced lyrics** from [LRCLIB](https://lrclib.net) (opt-in), centered and highlighted line by line.

<img src="docs/media/music.png" alt="Music tab with synced lyrics">

</td>
<td width="50%" valign="top">

### 📋 Clipboard that remembers
Opt-in history with search, pins and typed rows (links, e-mails, colors, files, images), plus on-device **OCR** (Apple Vision) so you can find a screenshot by the text inside it. `⌘1–9` copies a row back. Password managers and concealed items are never recorded.

<img src="docs/media/clipboard.png" alt="Clipboard tab">

</td>
</tr>
</table>

<p align="center">
  <img src="docs/media/home.png" alt="Home dashboard: weather, calendar, timer, system and Claude cards" width="820">
</p>

| | Feature | Notes |
|---|---|---|
| 🏝️ | **The island** | Hover to expand, collapse on leave, optional swipe gestures, notch or pill shape, adjustable size and position. |
| ☁️ | **Weather** | Current conditions with hourly and daily forecast. Opt-in; coordinates are rounded to ~1 km before leaving your Mac. |
| 📅 | **Calendar** | Upcoming events and a live countdown through EventKit (read-only for now). |
| ⏱️ | **Timers & Pomodoro** | Countdowns that stay accurate when the app is hidden, focus sessions, history and streaks. |
| 🤖 | **Claude usage** | Tokens from your local Claude Code logs, plus optional **live 5-hour and weekly limits with reset times** (see below). |
| 🔋 | **Battery alerts** | Plugged in, low, critical and full-charge notices. |
| ⬇️ | **Download alerts** | Starts and completions in `~/Downloads`. No fake progress bars: browsers do not expose one. |
| ⌨️ | **Command palette** | `⌃⌥K`: fuzzy search, apps, quick math, web search, custom commands. |
| 🎨 | **Themes** | Midnight, Graphite, Ocean, Forest, Sunset, Violet. |
| 🌍 | **English & Français** | Switch at runtime; the first-launch tour is localized too. |
| 🔌 | **Developer API** | Opt-in local HTTP API on `127.0.0.1`, token-protected, to push your own activities to the island. See [PLUGINS.md](PLUGINS.md). |

<p align="center">
  <img src="docs/media/themes.png" alt="Six themes: Midnight, Ocean, Forest, Sunset, Violet and Graphite" width="820">
</p>

### Your real Claude limits, on your notch
Pillar can show the same 5-hour and weekly percentages you see in Claude, with the time until they reset. It reads the login Claude Code already stored in your Keychain (macOS asks first) and sends only that token to Anthropic. It is **off by default**, never writes or logs the token, and backs off when rate-limited. Because it relies on an endpoint Anthropic has not documented, it can break without warning; the card then falls back to token counts from your local logs and says so. Details in [PRIVACY.md](PRIVACY.md).

## Privacy, in one table

| | |
|---|---|
| Account, analytics, telemetry | **None** |
| Network, default install | Spotify artwork only (track ID → `open.spotify.com`, image from Spotify's CDN) |
| Network, opt-in | Weather → Open-Meteo · Lyrics → LRCLIB · Live Claude limits → Anthropic |
| Clipboard | Opt-in, local, owner-only file permissions, password managers excluded |
| Developer API | Opt-in, `127.0.0.1` only, random per-install token, rejects browser requests |
| Secrets | Keychain only. Nothing sensitive is written to logs or to this repo. |

## Install

**Download:** the [Releases page](https://github.com/GrosHoogo/Pillar/releases) offers `Pillar-<version>.dmg` for macOS and `Pillar-Setup-<version>.exe` for Windows, once the first release is published. The builds are **not signed or notarized** yet (that needs paid developer accounts): macOS asks you to confirm the first launch (right-click > Open) and Windows SmartScreen may warn (More info > Run anyway). Check your download against `SHA256SUMS.txt`. Details in [`docs/RELEASING.md`](docs/RELEASING.md).

Or build it yourself — it takes a minute.

```bash
git clone https://github.com/GrosHoogo/Pillar.git
cd Pillar
Scripts/make-app.sh release        # builds build/Pillar.app (ad-hoc signed)
open build/Pillar.app
```

Requirements: **macOS 14 or later** (Liquid Glass needs macOS 26) and Xcode 16+ / the Swift 6 toolchain.

### Windows (early preview)

Install with `Pillar-Setup-<version>.exe` (per-user, no administrator rights) or run the single-file `Pillar-<version>-portable-win-x64.exe`; nothing else to install. A separate, smaller C# port lives in [`windows/`](windows/README.md): the same floating pill with music (any app that uses the Windows media controls), synced lyrics, clipboard history, timers, weather, calendar, Claude usage, a command palette, a welcome tour, English and French, gestures and themes. It is a different codebase from the Mac app and is **much younger**: it is built and tested by CI, but it has not been run on a real Windows PC by its author yet. Read [`windows/README.md`](windows/README.md) before trying it.

> If macOS blocks the first launch of an ad-hoc signed app, right-click it and choose **Open**.
>
> Building inside `~/Desktop` or another iCloud-synced folder can fail at code signing because of file metadata. `Scripts/check.sh` builds and tests with a scratch path outside iCloud; see [DEVELOPMENT.md](DEVELOPMENT.md).

### Permissions
Pillar asks only when you use the feature that needs it.

| Permission | Used for |
|---|---|
| Automation (Music, Spotify) | Playback controls, artwork and progress for Music; seeking in Spotify |
| Calendars | The calendar card |
| Location | The weather card (opt-in) |
| Keychain prompt | Live Claude limits (opt-in) |

## Use it
- **Open:** move the pointer onto the notch. **Close:** move away, or click elsewhere.
- **Switch tabs:** click, or swipe with two fingers.
- **Palette:** `⌃⌥K`.
- **Settings:** the gear tab inside the island, or the menu bar icon.

## Status & roadmap
Pillar is young: the core experience works, and a lot is still on the list. The honest, feature-by-feature view lives in [FEATURE_STATUS.md](FEATURE_STATUS.md).

- [x] Island engine, themes, gestures, pill shape, onboarding, English/French
- [x] Music, synced lyrics, clipboard history with OCR, timers, weather, calendar card, Claude usage
- [ ] File shelf (drag files onto the island and back out)
- [ ] Notification history, calendar and reminder creation
- [ ] Screenshot tools, file and image converters
- [ ] Live Claude Code sessions and approval requests on the island, Xcode build activities
- [ ] Codex, Cursor and Copilot usage
- [ ] Notarized DMG, Sparkle updates, Homebrew cask

Some things are intentionally **not** planned because macOS has no public API for them: replacing the system volume and brightness HUDs, face unlock, lock-screen widgets and hiding other apps' menu bar icons.

## Contributing
Issues and pull requests are welcome — start with [CONTRIBUTING.md](CONTRIBUTING.md). Architecture notes are in [ARCHITECTURE.md](ARCHITECTURE.md), and security reports go through [SECURITY.md](SECURITY.md). Please never put your own tokens, logs or screenshots of personal data in an issue.

If Pillar sounds useful, a ⭐ helps other people find it.

## License
[MIT](LICENSE). Pillar is an independent project, not affiliated with Apple or Anthropic. "Dynamic Island" is an Apple trademark, used here only to describe the inspiration.

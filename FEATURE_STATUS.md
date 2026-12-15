# Feature Status

Legend: ✅ implemented & tested · 🟡 implemented, not fully verified · ⛔ blocked by API limits · 📋 planned

Unit tests: 117 passing (logic in `PillarCore`). UI/visual behaviour has **not** been verified by automated UI tests.

## Windows port (`windows/`, early preview)
The Windows app is a separate C# / WPF codebase. Its logic (`Pillar.Core`: activities, island state machine, timers,
lyrics, clipboard store, weather, Claude usage and limits parsing, palette, gestures, battery and download rules, UI
strings) is covered by 75 xUnit tests. The WPF interface is only **compiled** by the author (cross-compiled on a Mac)
and built by the Windows CI job. It has **not been run on a real Windows PC yet**, so every UI row below is 🟡 at best.

| Feature | Status | Notes |
|---|---|---|
| Floating pill, hover to open, collapse delay | 🟡 | Topmost, non-activating tool window; primary monitor only |
| Activities, notices, music banner | 🟡 | Same state machine rules as the Mac app (tested) |
| Now Playing + controls + scrubbing | 🟡 | System media controls (GSMTC): Spotify, Apple Music, browsers, VLC… |
| Synced lyrics (opt-in) | 🟡 | LRCLIB; sends artist, title, album, duration |
| Clipboard history (opt-in) | 🟡 | Text and files only; sensitive formats and password managers skipped; no images/OCR yet |
| Timers, Focus, breaks | 🟡 | Engine tested; notification + system sound on finish |
| System stats (CPU, memory) | 🟡 | Sampled only while the Home tab is visible; shown as rings |
| Home dashboard (weather · calendar + timer · system + Claude) | 🟡 | Same layout as the Mac app |
| Weather (opt-in) | 🟡 | Parser ✅ tested; location through Windows' Geolocator; Open-Meteo with coordinates rounded to ~1 km; no place name (needs a map-service key) |
| Calendar (opt-in) | 🟡 | `Windows.ApplicationModel.Appointments`. May be unavailable to unpackaged desktop apps or depend on how accounts are set up; the card says so instead of faking events. No event creation yet |
| Claude local usage (5 h block, 7 days) | 🟡 | Log parser ✅ tested; estimate, labelled as such |
| Claude real limits (opt-in) | 🟡 | Parser ✅ tested. Endpoint is undocumented; reads `%USERPROFILE%\.claude\.credentials.json`; 429 back-off persisted. The credentials file location on Windows is assumed from Claude Code's behaviour and **not verified** |
| Command palette (Ctrl+Alt+K) | 🟡 | Fuzzy search, calculator, web search, Start-menu apps, clipboard, custom commands (URL/file only) ✅ engine tested |
| Battery and download notices | 🟡 | Detectors ✅ tested; downloads announce completion only |
| Microphone and speaker mute | 🟡 | Default devices through Core Audio; the microphone may not expose a mute control on every device |
| Welcome tour | 🟡 | Four steps; not clicked through on Windows |
| English / French (live switch) | 🟡 | Tables ✅ tested (same ids, every id used exists) |
| Island shape (Automatic / Flat / Pill) | 🟡 | Geometry ✅ tested |
| Gestures (two-finger swipes) | 🟡 | Recognizer ✅ tested. Scroll direction depends on the touchpad's settings; use "Reverse swipes" if inverted |
| Modules on/off | 🟡 | Now Playing, Battery, Timers, Downloads, Clipboard |
| Themes, size, collapse delay, launch at login | 🟡 | Per-user Run key |
| Tray icon, single instance | 🟡 | Localized menu |
| Volume HUD | ⛔ | Windows has no supported way to replace its own volume overlay |
| Notification history, file shelf, OCR, event creation, other AI providers | 📋 | Not ported yet |
| Multi-monitor placement, installer, code signing | 📋 | |

## Island engine
| Feature | Status | Notes |
|---|---|---|
| Non-activating floating panel, notch/virtual island | 🟡 | Panel verified to sit at the notch (179×32) when idle. |
| State machine, activity manager, geometry, settings | ✅ | Unit-tested. |
| Compact / multi-activity / notice / expanded views | 🟡 | Implemented; hover/click/animations not visually verified. |
| Multi-display, offset, size | 🟡 | Implemented; untested on multiple displays. |
| Reduce Motion | 🟡 | Curves switch; not audited everywhere. |
| Module system + per-module toggles | ✅ | Registry unit-tested. |
| First-launch onboarding (in-island tour: welcome, look & language, modules with permission notes, tips) | 🟡 | Rendered offscreen in EN/FR; flow not yet clicked through on screen. Re-run from the menu bar (“Welcome Tour…”). No UI tests yet. |
| French localization (runtime switch: System / English / Français) | 🟡 | String tables ✅ tested (same keys, matching placeholders). UI chrome, modules, notices and menus translated; palette search results (“Search Google for …”), calendar event titles, track metadata and error messages from macOS stay as-is. |
| Themes (Midnight, Graphite, Ocean, Forest, Sunset, Violet) | 🟡 | Tints the expanded gradient, selected tab and progress bars; the compact island stays black to blend with the notch. |
| Pill island shape (Automatic / Notch / Pill) | 🟡 | Geometry ✅ tested; rendering checked offscreen only. “Automatic” picks the pill on Macs without a notch. Not tested on a notch-less Mac or multiple displays. |
| Gestures: two-finger swipe between tabs / skip track on the media card, swipe down/up to open/close (opt-in), single-click-to-open, sensitivity | 🟡 | Recognizer ✅ tested (threshold, axis dominance, cooldown, one fire per gesture). Trackpad only (mouse wheels and inertia ignored). Not typed-input aware: no key monitoring, so “typing protection” is limited to threshold, dominance and cooldown. Chassis-tap gestures not implemented (no reliable public API). |

## Modules
| Module | Status | Notes |
|---|---|---|
| Battery alerts (plug, low, critical, full) | 🟡 | Detector ✅ tested; IOKit wiring runs but not exercised with a real battery event. |
| Volume HUD / replacing Apple's volume popup | — | Removed on request: Pillar leaves macOS's own volume HUD alone and no longer needs Accessibility for it. |
| Brightness / keyboard backlight HUD | ⛔ | No public API for brightness-change events. |
| Now Playing (Music, Spotify) | 🟡 | Parser/commands ✅ tested; live playback, controls and artwork unverified. Controls/artwork need Automation permission. |
| Spotify artwork without permission (oEmbed), track-change banner, compact artwork + waveform | 🟡 | Network endpoints verified with real requests; visuals unverified. |
| Synced lyrics (LRCLIB, opt-in) | 🟡 | Parser ✅ tested; live endpoint verified; UI unverified. Sync needs a known playhead (Spotify: yes; Music: needs Automation). |
| System-wide Now Playing, favorites, shuffle/repeat UI, app volume | 📋 | System API is private; `setShuffle` command exists, no UI. |
| Timers, stopwatch, Pomodoro, history, streak | ✅ | Engine unit-tested (wall-clock based); menu/island controls 🟡. |
| Clipboard history (opt-in) | 🟡 | Store/classifier/privacy ✅ tested; monitor + palette search unverified live. No auto-paste (needs Accessibility). No Maccy/Alfred import yet. |
| Command palette ⌃⌥K | 🟡 | Engine/calc/search/custom ✅ tested; hotkey registers; panel UI (focus, arrows, ⌘1–9) not verified. File search 📋. |
| Downloads | 🟡 | Tracker ✅ tested; start/complete only — no percentage (not available). |
| Developer API + plugin registry | ✅/🟡 | Handler/parser/limits ✅ tested; real socket verified for 401/403 and loopback binding; authenticated flow only via unit tests. In-process plugins, MCP 📋. |
| AI usage — Claude Code | 🟡 | Parser ✅ tested; matches real log fields. Tokens only; no cost/limits. Codex, Cursor, Copilot, API/Keychain providers 📋. |
| Notifications mirroring/history, calendar, reminders, file shelf, converters, OCR, screenshots, camera, audio mixer/EQ, AirPods, widgets, terminal, Xcode/agent activities, translation, lyrics, window tools | 📋 | Not started. |
| Face Unlock, lock-screen widgets, menu-bar hiding | ⛔ | Not supported by public APIs; no implementation. |
| README media (banner, stills, tour GIF) | ✅ | Generated by `Scripts/make-readme-media.sh` from the real SwiftUI views with fictional data (debug builds only). Not screen recordings. |
| Release: DMG (unsigned) | 🟡 | `Scripts/make-dmg.sh` builds, verifies and mounts correctly locally; `release.yml` builds it on a tag. Ad-hoc signed, **not notarized**. |
| Release: Developer ID signing, notarization, Sparkle, Homebrew | 📋 | Needs a paid Apple Developer account (see `docs/RELEASING.md`). |
| Windows release: self-contained exe, installer (Inno Setup), portable exe | 🟡 | The single-file publish compiles; the installer script and the release workflow have not run yet. Unsigned (SmartScreen warns). |

## Dashboard (Home tab)

| Feature | Status | Notes |
|---|---|---|
| Weather card | 🟡 Partial | Opt-in. CoreLocation + Open-Meteo (coordinates rounded to ~1 km). Parser and URL builder tested; the live location prompt and rendering are unverified. |
| Claude usage card | 🟡 Partial | Local logs: tokens for an *estimated* 5 h window, today and 7 days. Optional **live limits** (opt-in): real 5 h and weekly percentages with reset times, from Anthropic's undocumented usage endpoint using Claude Code's Keychain login. Parser ✅ unit-tested; the live call returned HTTP 200 and rendered with a real account (2026-12-15), but it depends on an undocumented endpoint that may change or rate-limit (HTTP 429 seen after repeated calls; Pillar now backs off). The Keychain token lasts a few hours and is only renewed when Claude Code's CLI runs; a token from `claude setup-token` lacks the needed scope. Token refresh is left to Claude Code. |
| Quick toggles: focus timer, mic mute, sound mute | 🟡 Partial | Core Audio / IOKit public APIs. Mic mute only on input devices that expose a mute or volume control. |
| Camera mirror, lock screen button | ⛔ Not built | Camera needs a capture preview (planned); there is no public API to lock the screen. |
| Clipboard tab (search, typed rows, ⌘1–9 copy, pin, OCR badge) | 🟡 Partial | Rows/OCR search logic tested; typing in the search field (panel becomes key on click) and ⌘1–9 hotkeys unverified on screen. Copies back to the clipboard; no auto-paste. |

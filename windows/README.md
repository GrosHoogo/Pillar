# Pillar for Windows (early preview)

A floating "pill" at the top of your screen that opens into a dashboard when you hover it — the Windows sibling of the
macOS app in this repository. It is a **separate C# / WPF codebase**; the Mac app is untouched.

> **Status: early preview.** The core logic has 75 unit tests and CI builds the app on Windows, but the author has not
> run the interface on a real Windows PC yet. Expect rough edges and please report them.

## What works (by design)
| | |
|---|---|
| **Pill** | Topmost, borderless, never steals focus (`WS_EX_NOACTIVATE`), centered on the primary monitor, hover to open, configurable collapse delay, Reduce-animations aware |
| **Now Playing** | Anything that uses the Windows media controls: Spotify, Apple Music, browsers, VLC… Artwork, progress, previous / play-pause / next, click the bar to seek. No permission prompt needed |
| **Lyrics** | Synced lyrics from [LRCLIB](https://lrclib.net), **opt-in** (it sends artist, title, album and duration) |
| **Clipboard** | **Opt-in** history of text and files, search, pin, delete, copy again. Windows' "exclude from history" formats and password managers are never recorded. Images are not captured yet |
| **Timers** | Countdowns and focus sessions with automatic breaks; shown as activities in the collapsed pill |
| **System** | CPU and memory, sampled only while the Home tab is visible |
| **Home dashboard** | The same three columns as the Mac app: weather · calendar and timer · system and Claude |
| **Weather** | **Opt-in.** Uses your approximate location (Windows location permission) and Open-Meteo. Hourly and 5-day forecast, °C or °F |
| **Calendar** | **Opt-in** (button on the card). Upcoming appointments through the Windows appointments store, with a live countdown. Shows a clear message if your calendar accounts are not reachable from a desktop app |
| **Claude usage** | Token counts from your local Claude Code logs (`%USERPROFILE%\.claude\projects`), always labelled as an estimate. **Opt-in** real limits (5-hour and weekly percentages and reset times) read Claude Code's login file and ask Anthropic once every few minutes; a rate limit is respected and remembered |
| **Command palette** | `Ctrl+Alt+K`: fuzzy commands, calculator, web search (`g`, `yt`, `w`, …), Start-menu apps, clipboard history, your own commands in `%APPDATA%\Pillar\commands.json` (URLs and files only). `Ctrl+1–9` runs a result |
| **Battery and downloads** | Notices for plugged in, unplugged, low, critical and full; new files in your Downloads folder (completion only, no fake progress) |
| **Quick actions** | Focus session, microphone mute, speaker mute (default devices), collapse |
| **Welcome tour** | Four steps on first launch (look and language, modules, tips); reopen it from the tray menu |
| **Languages** | English and French, switched live; follows Windows by default |
| **Island shape** | Automatic / Flat (flush with the top edge) / Pill, plus size and position |
| **Gestures** | Two-finger swipe between tabs, skip track on the music banner, optional swipe down/up to open/close, sensitivity and a reverse option. Precision touchpads only |
| **Modules** | Now Playing, Battery, Timers, Downloads and Clipboard can each be switched off |
| **Look** | Six themes, adjustable size, tray icon, optional launch at login |

Not ported yet: creating events and reminders, notification history, file shelf, OCR, volume HUD (Windows has no supported
way to replace its own), multi-monitor placement, other AI providers, installer and signing. See
[`FEATURE_STATUS.md`](../FEATURE_STATUS.md).

## Requirements
- Windows 10 (19041) or Windows 11
- [.NET 8 Desktop Runtime](https://dotnet.microsoft.com/download/dotnet/8.0) (to run), .NET 8 SDK (to build)

## Build and run
```powershell
git clone https://github.com/GrosHoogo/Pillar.git
cd Pillar\windows
dotnet run --project src\Pillar.App -c Release
```
Tests (platform-independent core): `dotnet test tests\Pillar.Core.Tests`.

CI also publishes a framework-dependent `win-x64` build as a workflow artifact (not signed).

## Layout
```
windows/
├── src/Pillar.Core/   UI-free logic: activities, island state machine, timers, lyrics, clipboard, persistence
├── src/Pillar.App/    WPF app: window, views, services (media, clipboard, stats), Win32 helpers
└── tests/Pillar.Core.Tests/   xUnit
```
The core mirrors the Swift `PillarCore` rules (priorities, state machine, timer accuracy), so behavior matches the Mac app.

## Privacy
Local-first, no account, no telemetry. The only network requests are the ones you opt into: LRCLIB lyrics, Open-Meteo weather
(coordinates rounded to about 1 km) and the Claude limits request. Settings and history live in `%APPDATA%\Pillar` and are
written atomically. See [`PRIVACY.md`](../PRIVACY.md).

The Claude limits feature reads `%USERPROFILE%\.claude\.credentials.json` only after you turn it on, keeps the token in
memory for the request, never writes, logs or refreshes it, and talks to an endpoint Anthropic has not documented: it can
change or rate-limit without notice.

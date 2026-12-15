# Pillar for Windows (early preview)

A floating "pill" at the top of your screen that opens into a dashboard when you hover it — the Windows sibling of the
macOS app in this repository. It is a **separate C# / WPF codebase**; the Mac app is untouched.

> **Status: early preview.** The core logic has unit tests and CI builds the app on Windows, but the author has not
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
| **Look** | Six themes, adjustable size, tray icon, optional launch at login |

Not ported yet: weather, calendar, battery notices, Claude limits, command palette, file shelf, OCR, multi-monitor
placement, installer and signing. See [`FEATURE_STATUS.md`](../FEATURE_STATUS.md).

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
Local-first, no account, no telemetry. The only network request is the optional LRCLIB lookup. Settings and history live
in `%APPDATA%\Pillar` and are written atomically. See [`PRIVACY.md`](../PRIVACY.md).

# Development Log

## Session 1 — Milestone 1 (foundation) + start of Milestone 2
Repository was empty; bootstrapped from scratch (macOS 14+, Swift 6 language mode).

**Done:** package layout, activity model/manager, island state machine, geometry, settings store,
floating panel, basic compact/expanded/notice views, menu bar, settings window, 23 unit tests, CI workflow,
ARCHITECTURE/SECURITY docs.

**Build/test:** `swift build` and `swift test` pass (23 tests, 0 failures).
Launched the app: process idles at 0.0% CPU, panel present at notch position.

**Known issues / notes**
- Building inside `~/Desktop` fails at codesign (iCloud adds Finder metadata). Use
  `swift test --scratch-path ~/.cache/pillar-build`.
- No Xcode project yet (planned via XcodeGen) and no `.app` bundle script / Info.plist (`LSUIElement`).
- Visual behaviour (hover, click, animations) not yet verified on screen; no UI tests.
- Localization catalogs, onboarding, and all feature modules not started.

**Next:** Info.plist/app bundle + XcodeGen project, UI verification, Now Playing, Battery/Volume HUDs,
notifications, then Milestone 4.

## Session 2
- Enforced macOS-only: `Package.swift` declares only macOS, `PlatformGuard.swift` errors on other OSes, `Info.plist` lists `MacOSX` as the sole supported platform.
- Added `Resources/Info.plist` (LSUIElement, min macOS 14) and `Scripts/make-app.sh`; launched the bundled app, panel appears at the notch.

## Session 3 — modules
Added module system; Battery, Volume, Now Playing, Timers, Clipboard, Downloads, Developer API modules;
command palette; Claude Code usage tab; docs (PLUGINS, PRIVACY, CHANGELOG, CONTRIBUTING, DEVELOPMENT, SUPPORT, CODE_OF_CONDUCT).

**Build/test:** `Scripts/check.sh` → 88 tests, 0 failures. App launches, ~0.4% CPU idle, panel at notch.
**Verified live:** API socket (loopback-only bind, 401 without/with bad token, 403 with Origin). Palette hotkey registered (no warning logged).
**Not verified:** visual UI, palette interaction, live music/battery/volume events, multi-display.
**Next:** UI verification pass (computer-use), onboarding + localization, notifications/calendar, file shelf, Xcode project, UI tests.

## Session 4 — dashboard, music, Claude limits, polish (2026-12)
**Done:** hover-to-open island with themes, pill shape, gestures, in-island Settings tab, onboarding and French;
Home dashboard (weather, calendar, timer, system, Claude); Music tab with synced lyrics and pause/resume animation;
Clipboard tab with OCR search; live Claude limits (opt-in); app icon and menu bar icon; history rewritten to the
GitHub noreply identity; README with banner, stills and tour GIF.

**Removed on request:** Activity tab, keep-awake button, pin button, double-click to open, and the Volume HUD replacement
(macOS's own volume popup is left alone, so Pillar no longer needs Accessibility for it).

**Fixed:** `JSONFileStore` used `.completeFileProtection`, which fails with EPERM on macOS 27 and would silently lose
clipboard/timer history; it now writes atomically and sets owner-only (0600) permissions. Menu-bar crash from an Automation
probe on the main thread; stray empty SwiftUI Settings window; CI failures from Swift 6.2 isolation checks and the
Liquid Glass SDK (compiled only on Swift 6.2+).

**Build/test:** `Scripts/check.sh` → 117 tests, 0 failures; CI green on the previous push. Release build compiles.
**Not verified:** gestures, pill shape on a notch-less Mac, multiple displays, battery events, Apple Music controls.
**README media:** rendered offscreen from the real views with fictional data (`Scripts/make-readme-media.sh`, debug build
only). They are not screen recordings.
**Next:** file shelf, notifications, calendar/reminder creation, OCR/screenshot tools, Claude Code sessions via hooks,
UI tests, signed/notarized release.

## Session 5 — Windows port (`windows/`)
Started a C# / .NET 8 port in the same repository, without touching the Mac app.
**Done:** `Pillar.Core` (activities, island state machine and geometry, timer engine, LRC parser, clipboard store and
privacy policy, atomic JSON persistence, settings) with 40 xUnit tests; `Pillar.App` (WPF): non-activating floating pill,
hover to open/collapse with animation, Home / Music / Clipboard / Settings tabs, system Now Playing (GSMTC), LRCLIB
lyrics (opt-in), opt-in clipboard history via `AddClipboardFormatListener`, timers and focus sessions, CPU/memory stats,
themes, tray icon, single instance, launch at login. `.github/workflows/windows.yml` builds, tests and publishes an
artifact on `windows-latest`.
**Build/test:** `dotnet test` → 40 passed (on a Mac, net8.0 on the .NET 11 runtime with roll-forward). The WPF app
cross-compiles on macOS with `EnableWindowsTargeting`. **It has not been run on Windows.**
**Not ported:** weather, calendar, battery notices, Claude limits, command palette, file shelf, images and OCR in the
clipboard, multi-monitor placement, installer/signing.
**Next:** run it on a real PC and fix what the CI cannot see (DPI, focus behaviour, GSMTC edge cases), then port the
missing modules.

## Session 6 — Windows parity push
Ported most of the remaining Mac app to the Windows app.
**Core (tested):** weather (Open-Meteo parser, WMO codes), Claude Code log parser and aggregator, Claude limits parser,
palette (fuzzy matcher, calculator, search engines, custom commands), swipe recognizer, battery and download detectors,
settings, English/French tables, flat/pill geometry. 75 tests pass.
**App:** weather and calendar cards (opt-in), Claude card (local estimate, optional real limits with persisted 429
back-off), system rings, Mac-style three-column Home, header actions (palette, focus, mic, speaker, collapse), full
Settings tab, four-step welcome tour, `Ctrl+Alt+K` palette window, two-finger swipes (WM_MOUSEHWHEEL and wheel events),
flat/pill shapes, module switches, battery and download notices, live English/French, localized tray menu.
**Not run on Windows.** Everything above was compiled on a Mac and is built by the Windows CI job only.
**Not ported:** event/reminder creation, notification history, file shelf, OCR, volume HUD (no supported replacement
API), multi-monitor placement, other AI providers, installer and signing.
**Next:** run on a real PC and fix what CI cannot see (DPI, focus behaviour, calendar/location availability, where
Claude Code stores its login, touchpad scroll direction).

## Session 7 — Packaging
Added `Scripts/make-dmg.sh` (stages Pillar.app + an Applications shortcut + a first-launch note, `hdiutil create`, `hdiutil
verify`); verified locally that the DMG mounts, contains the stamped version (0.1.0) and a valid ad-hoc signature.
`make-app.sh` now stamps `PILLAR_VERSION` into the bundle. Windows: version metadata in the csproj, a self-contained
single-file `dotnet publish` (78 MB `Pillar.exe`, cross-published from the Mac, PE32+ x64, **never run**), an Inno Setup script
(`windows/installer/Pillar.iss`: per-user, EN/FR, closes a running instance via the app mutex, optional autostart) and
`.github/workflows/release.yml` (tag `v*` builds both platforms and creates a draft release with SHA256SUMS).
**Not verified:** the Inno Setup script and the release workflow have not run yet. **Not done:** Developer ID signing,
notarization, Windows code signing, Sparkle, Homebrew (they need paid credentials; documented in `docs/RELEASING.md`).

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

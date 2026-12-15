# Changelog

## Unreleased
- Distribution: `Scripts/make-dmg.sh` for a macOS DMG, a self-contained single-file Windows exe, an Inno Setup per-user installer and a tag-triggered `release.yml` that creates a draft GitHub release with checksums. All unsigned; see `docs/RELEASING.md`.
- Windows: early preview of a C# / WPF port in `windows/` with its own CI workflow: floating pill, system Now Playing, lyrics, clipboard history, timers, the three-column Home (weather, calendar, system, Claude usage and limits), command palette, welcome tour, English/French, gestures, island shapes and themes.
- Island engine: floating non-activating panel, notch/virtual island, state machine, activity manager.
- Modules: Battery, Volume/Output HUD, Now Playing (Music/Spotify), Timers & Pomodoro, Clipboard, Downloads, Developer API.
- Command palette (⌃⌥K) with fuzzy search, calculator, web search, apps, clipboard, custom commands.
- AI usage (Claude Code local logs).

### Fixes
- History files (clipboard, timers) are written with owner-only permissions; the iOS-only file protection option made saves fail on macOS 27.
- README rewritten with a banner, screenshots and a tour GIF.

### Claude
- Optional live Claude limits (5 h and weekly percentages with reset times), opt-in, via Claude Code's Keychain login.

### Interface
- First-launch onboarding inside the island, plus a “Welcome Tour…” menu item.
- French translation with a runtime language switch (System / English / Français).
- Six color themes and a floating pill island shape (Automatic / Notch / Pill).
- Gestures: two-finger swipe between tabs, swipe to skip tracks on the media card, optional swipe-to-open, optional single-click open, and a sensitivity setting.

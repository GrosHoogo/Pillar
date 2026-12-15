# GitHub repository setup

Copy-paste values for the repository page (Settings and the "About" gear on the main page).

**Description** (350 characters max)

> A native, privacy-first Dynamic Island for macOS: music with synced lyrics, clipboard history, timers, weather, calendar and Claude usage limits, one hover away. Swift 6, SwiftUI and AppKit, zero dependencies, no telemetry.

**Website:** leave empty until there is a release page.

**Topics**

`macos` `swift` `swiftui` `appkit` `dynamic-island` `notch` `menubar` `liquid-glass` `now-playing` `spotify` `apple-music` `lyrics` `clipboard-manager` `pomodoro` `productivity` `claude` `claude-code` `privacy` `open-source` `macos-app`

**Social preview:** Settings > General > Social preview > upload `docs/media/social-preview.png` (1280x640).

**Features to enable:** Issues, Discussions (for questions and ideas). Disable Wikis and Projects until they are used.

**Settings worth turning on:** "Always suggest updating pull request branches", "Automatically delete head branches", and a branch protection rule on `main` requiring the CI workflow.

**Before making the repository public**
- Settings > Emails: keep your address private and block command-line pushes that expose it.
- Settings > Code security: enable private vulnerability reporting (referenced by `SECURITY.md`) and secret scanning.
- Check the Actions tab: the last run on `main` should be green.

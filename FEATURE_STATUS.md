# Feature Status

Legend: ✅ implemented · 🟡 partial · ⛔ blocked by API limits · 📋 planned

## Island engine
| Feature | Status | Notes |
|---|---|---|
| Floating non-activating panel over menu bar/notch | 🟡 | Panel verified to exist at the notch position (179×32 on this Mac). Interactions not yet visually verified. |
| Physical notch detection / virtual island | ✅ | Public `NSScreen` APIs. |
| Idle / compact / multi-activity / notification / expanded | 🟡 | State machine unit-tested; views are basic. |
| Hover expand, click toggle, click-outside collapse | 🟡 | Implemented, not yet UI-tested. |
| Activity manager with priorities and expiry | ✅ | Unit-tested. |
| Multi-display selection & offset | 🟡 | Settings + screen-change observer; untested on multiple displays. |
| Reduce Motion | 🟡 | Animation curves switch; not audited everywhere. |
| Menu bar item, settings window | 🟡 | General + Island tabs only. |
| Settings persistence | ✅ | UserDefaults JSON, unit-tested. |
| Full-screen compatibility | 🟡 | `fullScreenAuxiliary` set; unverified. |

## Everything else
Now Playing, Notifications, System HUDs, Audio, Clipboard, Command Palette, Search, AI Usage, Timers,
Calendar, File Shelf, Downloads, Utilities, Camera/Privacy, Developer tools, Agents, Gestures, Widgets,
Plugin system and local API, Onboarding, Localization, Sparkle/notarization/DMG: 📋 planned.

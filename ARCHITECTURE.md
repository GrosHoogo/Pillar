# Architecture

Pillar is a Swift package with three targets:

| Target | Role |
|---|---|
| `PillarCore` | UI-free logic: activity model/manager, island state machine, geometry math, settings store. Unit-tested. |
| `Pillar` | The macOS app: AppKit window management (`NSPanel`), SwiftUI views, menu bar, settings window. |
| `PillarCoreTests` | XCTest suite for `PillarCore`. |

## Data flow
`ActivityManager` (activities) → `IslandViewModel` → `IslandStateMachine` (pure) → target `IslandMode`
→ `IslandGeometry` (sizes) → SwiftUI content size (animated) + `IslandWindowController` (panel frame).

The panel frame grows immediately on expansion and shrinks only after the collapse animation, so the
transparent area never blocks clicks on the desktop. The panel is non-activating and never key.

## Public APIs only
Notch size comes from `NSScreen.safeAreaInsets` and `auxiliaryTop{Left,Right}Area`. No private APIs are used.

## Adding a feature module
Feature modules publish `Activity` values to `ActivityManager` (or call `IslandViewModel.presentNotice`).
They must be independently enable-able and must not depend on each other.

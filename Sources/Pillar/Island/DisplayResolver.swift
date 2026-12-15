import AppKit
import PillarCore

/// Chooses the screen that hosts the island and measures its physical notch (public APIs only).
@MainActor
enum DisplayResolver {
    static func displayID(of screen: NSScreen) -> UInt32? {
        (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    }

    static func screen(for preference: DisplayPreference) -> NSScreen? {
        switch preference {
        case .specific(let id):
            if let match = NSScreen.screens.first(where: { displayID(of: $0) == id }) { return match }
            return automatic()
        case .main:
            return NSScreen.main ?? NSScreen.screens.first
        case .automatic:
            return automatic()
        }
    }

    private static func automatic() -> NSScreen? {
        NSScreen.screens.first(where: { notchSize(of: $0) != nil }) ?? NSScreen.screens.first
    }

    /// Size of the physical camera housing, or `nil` if the screen has none.
    static func notchSize(of screen: NSScreen) -> CGSize? {
        let inset = screen.safeAreaInsets.top
        guard inset > 0,
              let left = screen.auxiliaryTopLeftArea,
              let right = screen.auxiliaryTopRightArea else { return nil }
        let width = screen.frame.width - left.width - right.width
        guard width > 0 else { return nil }
        return CGSize(width: width, height: inset)
    }

    static func displayName(_ screen: NSScreen) -> String { screen.localizedName }
}

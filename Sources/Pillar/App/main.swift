import AppKit

// Pillar is a menu bar / accessory app: no SwiftUI scenes, so macOS never creates an empty
// "Settings" window. Every window is owned by `AppDelegate`.
let application = NSApplication.shared
let appDelegate = AppDelegate()
application.delegate = appDelegate
application.setActivationPolicy(.accessory)
application.run()

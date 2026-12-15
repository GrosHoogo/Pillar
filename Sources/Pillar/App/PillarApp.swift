import SwiftUI

@main
struct PillarApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        // Pillar is a menu bar / accessory app; windows are managed by AppDelegate.
        Settings { EmptyView() }
    }
}

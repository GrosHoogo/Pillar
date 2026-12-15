import AppKit

/// Status-bar item giving access to the island, settings and quit.
@MainActor
final class MenuBarController: NSObject {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private unowned let delegate: AppDelegate

    init(delegate: AppDelegate) {
        self.delegate = delegate
        super.init()
        item.button?.image = NSImage(systemSymbolName: "capsule.tophalf.filled", accessibilityDescription: "Pillar")
        let menu = NSMenu()
        menu.addItem(withTitle: "Toggle Island", action: #selector(toggle), keyEquivalent: "").target = self
        #if DEBUG
        menu.addItem(withTitle: "Start Test Activity (Debug)", action: #selector(testActivity), keyEquivalent: "").target = self
        #endif
        menu.addItem(.separator())
        menu.addItem(withTitle: "Settings…", action: #selector(settings), keyEquivalent: ",").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Pillar", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        item.menu = menu
    }

    @objc private func toggle() { delegate.toggleIsland() }
    @objc private func settings() { delegate.showSettings() }
    #if DEBUG
    @objc private func testActivity() { delegate.startTestActivity() }
    #endif
}

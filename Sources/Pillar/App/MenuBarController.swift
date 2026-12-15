import AppKit
import PillarCore

/// Modules that add items to the status-bar menu adopt this protocol.
@MainActor
protocol MenuContributing: AnyObject {
    func menuItems() -> [NSMenuItem]
}

/// Status-bar item giving access to the island, module menus, settings and quit.
@MainActor
final class MenuBarController: NSObject, NSMenuDelegate {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private unowned let delegate: AppDelegate

    init(delegate: AppDelegate) {
        self.delegate = delegate
        super.init()
        item.button?.image = Self.glyph()
        item.button?.toolTip = L10n.tr("Pillar — Everything, in one little space.")
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
    }

    /// The Pillar "P" as a template image (adapts to light/dark menu bars); falls back to a symbol.
    private static func glyph() -> NSImage? {
        guard let url1 = Bundle.main.url(forResource: "MenuBarIcon", withExtension: "png"),
              let url2 = Bundle.main.url(forResource: "MenuBarIcon@2x", withExtension: "png"),
              let image = NSImage(contentsOf: url1), let retina = NSImage(contentsOf: url2),
              let rep = retina.representations.first else {
            return NSImage(systemSymbolName: "capsule.tophalf.filled", accessibilityDescription: "Pillar")
        }
        image.addRepresentation(rep)
        image.size = NSSize(width: 15.5, height: 15)
        image.isTemplate = true
        image.accessibilityDescription = "Pillar"
        return image
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        add(menu, "Toggle Island", #selector(toggle))
        add(menu, "Command Palette  ⌃⌥K", #selector(palette))
        for module in delegate.registry.modules where delegate.registry.running.contains(module.descriptor.id) {
            if let contributor = module as? MenuContributing {
                menu.addItem(.separator())
                contributor.menuItems().forEach(menu.addItem)
            }
        }
        #if DEBUG
        menu.addItem(.separator())
        add(menu, "Start Test Activity (Debug)", #selector(testActivity))
        #endif
        menu.addItem(.separator())
        add(menu, "Settings…", #selector(settings), key: ",")
        add(menu, "Welcome Tour…", #selector(tour))
        menu.addItem(.separator())
        menu.addItem(withTitle: L10n.tr("Quit Pillar"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    }

    private func add(_ menu: NSMenu, _ title: String, _ action: Selector, key: String = "") {
        let i = NSMenuItem(title: L10n.tr(title), action: action, keyEquivalent: key)
        i.target = self
        menu.addItem(i)
    }

    @objc private func toggle() { delegate.toggleIsland() }
    @objc private func palette() { delegate.showPalette() }
    @objc private func settings() { delegate.showSettings() }
    @objc private func tour() { delegate.viewModel.startOnboarding() }
    #if DEBUG
    @objc private func testActivity() { delegate.startTestActivity() }
    #endif
}

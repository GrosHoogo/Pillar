import AppKit
import PillarCore
import SwiftUI
import os

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let log = Logger(subsystem: "app.pillar.Pillar", category: "lifecycle")

    let settings = SettingsStore()
    let activities = ActivityManager()
    let nowPlaying = NowPlayingStore()
    private(set) var viewModel: IslandViewModel!
    private var windowController: IslandWindowController?
    private var menuBar: MenuBarController?
    private(set) var registry: ModuleRegistry!
    private var settingsWindow: NSWindow?

    func applicationWillFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        viewModel = IslandViewModel(activities: activities, settingsStore: settings, nowPlaying: nowPlaying)
        windowController = IslandWindowController(viewModel: viewModel)
        registry = ModuleRegistry(context: ModuleContext(
            activities: activities,
            presentNotice: { [weak self] in self?.viewModel.presentNotice($0) }))
        registerModules()
        registry.apply(overrides: settings.settings.moduleOverrides)
        settings.onChange = { [weak self] new in
            guard let self else { return }
            self.viewModel.settingsChanged()
            self.windowController?.screenParametersChanged()
            self.registry.apply(overrides: new.moduleOverrides)
        }
        menuBar = MenuBarController(delegate: self)
        log.info("Pillar launched")
    }

    func applicationWillTerminate(_ notification: Notification) {
        registry.stopAll()
        windowController?.tearDown()
    }

    /// Single place where feature modules are registered.
    private func registerModules() {
        registry.register(BatteryModule())
        registry.register(VolumeModule())
        registry.register(NowPlayingModule(store: nowPlaying))
        registry.register(TimerModule())
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func showSettings() {
        if settingsWindow == nil {
            let window = NSWindow(
                contentRect: .zero,
                styleMask: [.titled, .closable],
                backing: .buffered, defer: false)
            window.title = "Pillar Settings"
            window.contentView = NSHostingView(rootView: SettingsView(store: settings, modules: registry.modules.map(\.descriptor)))
            window.isReleasedWhenClosed = false
            window.center()
            settingsWindow = window
        }
        NSApp.activate()
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    func toggleIsland() { viewModel.toggleExpanded() }

    #if DEBUG
    /// Development aid: starts a clearly-labelled test activity to exercise the island.
    func startTestActivity() {
        let id = UUID().uuidString
        activities.upsert(Activity(
            id: id, title: "Test activity", subtitle: "Debug build only",
            iconSystemName: "hammer.fill", progress: 0,
            expiresAt: Date().addingTimeInterval(30)))
        Task { @MainActor [activities] in
            for step in 1...10 {
                try? await Task.sleep(for: .seconds(2))
                guard activities.update(id: id, { $0.progress = Double(step) / 10 }) else { return }
            }
        }
    }
    #endif
}

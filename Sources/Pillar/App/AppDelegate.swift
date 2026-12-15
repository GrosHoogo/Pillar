import AppKit
import Carbon.HIToolbox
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
    private var hud: HUDController!
    private(set) var registry: ModuleRegistry!
    private var palette: PaletteController!
    private let timers = TimerModule()
    private let clipboard = ClipboardModule()
    private let commands = CommandsProvider()

    func applicationWillFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
    }

    /// Menu-bar-only apps have no main menu, so ⌘C/⌘V/⌘A would not reach text fields without one.
    private func installEditMenu() {
        let main = NSMenu()
        let editItem = NSMenuItem()
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = edit
        main.addItem(editItem)
        NSApp.mainMenu = main
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        installEditMenu()
        viewModel = IslandViewModel(activities: activities, settingsStore: settings, nowPlaying: nowPlaying,
                                  timers: timers.engine, clipboard: clipboard.store)
        windowController = IslandWindowController(viewModel: viewModel)
        hud = HUDController(settings: settings)
        registry = ModuleRegistry(context: ModuleContext(
            activities: activities,
            presentNotice: { [weak self] notice in
                // Level HUDs (volume, battery) float as glass; other notices use the island banner.
                if notice.level != nil { self?.hud.show(notice) } else { self?.viewModel.presentNotice(notice) }
            },
            presentMedia: { [weak self] in self?.viewModel.presentMediaBanner() }))
        registerModules()
        registry.apply(overrides: settings.settings.moduleOverrides)
        settings.onChange = { [weak self] new in
            guard let self else { return }
            self.viewModel.settingsChanged()
            self.windowController?.screenParametersChanged()
            self.registry.apply(overrides: new.moduleOverrides)
            self.viewModel.modulesChanged()
        }
        setUpPalette()
        viewModel.modules = registry.modules.map(\.descriptor)
        viewModel.modulesChanged()
        menuBar = MenuBarController(delegate: self)
        log.info("Pillar launched")
        viewModel.settingsChanged()
        if !settings.settings.onboardingCompleted {
            // Let the island settle at the notch first, then open the tour.
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(1))
                if CommandLine.arguments.contains(where: { $0.hasPrefix("--snapshot") }) { return }
                self?.viewModel.startOnboarding()
            }
        }
        #if DEBUG
        runSnapshotIfRequested()
        #endif
    }

    func applicationWillTerminate(_ notification: Notification) {
        registry.stopAll()
        windowController?.tearDown()
    }

    /// Single place where feature modules are registered.
    private func registerModules() {
        registry.register(BatteryModule())
        registry.register(NowPlayingModule(store: nowPlaying))
        registry.register(timers)
        registry.register(clipboard)
        registry.register(DownloadsModule())
        registry.register(LocalAPIModule())
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    /// Settings live inside the island: open it on the Settings tab.
    func showSettings() { viewModel.showSettings() }

    /// Quick actions only act if the Timers module is enabled; otherwise they tell the user.
    private func startTimer(minutes: Int) {
        guard registry.running.contains("timers") else { return notifyTimersOff() }
        timers.startCountdown(minutes: minutes)
    }

    private func startFocus() {
        guard registry.running.contains("timers") else { return notifyTimersOff() }
        timers.startFocus()
    }

    private func notifyTimersOff() {
        viewModel.presentNotice(IslandNotice(title: "Timers are off", subtitle: "Enable them in Settings › Modules", systemImage: "timer"))
    }

    func showPalette() { palette.toggle() }

    private func setUpPalette() {
        let engine = PaletteEngine()
        engine.providers = [
            commands,
            CalculatorProvider(copy: { text in
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(text, forType: .string)
            }),
            WebSearchProvider(open: { NSWorkspace.shared.open($0) }),
            ApplicationsProvider(),
            ClipboardProvider(module: clipboard, isEnabled: { [weak self] in self?.registry.running.contains("clipboard") == true }),
            CustomCommandsProvider(),
        ]
        palette = PaletteController(engine: engine)
        commands.commands = [
            PaletteCommand(id: "pillar.island", title: "Toggle Island", systemImage: "capsule.tophalf.filled", keywords: ["expand", "collapse"]) { [weak self] in self?.toggleIsland() },
            PaletteCommand(id: "pillar.settings", title: "Pillar Settings", subtitle: "Preferences", systemImage: "gearshape", keywords: ["preferences", "options"]) { [weak self] in self?.showSettings() },
            PaletteCommand(id: "pillar.clipboard", title: "Clipboard History", subtitle: "Search what you copied", systemImage: "doc.on.clipboard") { [weak self] in
                self?.palette.show(query: "cb ")
            },
            PaletteCommand(id: "pillar.clipboard.clear", title: "Clear Clipboard History", systemImage: "trash", keywords: ["clipboard"]) { [weak self] in self?.clipboard.clearHistory() },
            PaletteCommand(id: "timer.5", title: "Start 5 minute timer", systemImage: "timer", keywords: ["countdown"]) { [weak self] in self?.timers.startCountdown(minutes: 5) },
            PaletteCommand(id: "timer.10", title: "Start 10 minute timer", systemImage: "timer", keywords: ["countdown"]) { [weak self] in self?.timers.startCountdown(minutes: 10) },
            PaletteCommand(id: "timer.25", title: "Start 25 minute timer", systemImage: "timer", keywords: ["countdown"]) { [weak self] in self?.timers.startCountdown(minutes: 25) },
            PaletteCommand(id: "timer.focus", title: "Start Pomodoro focus", systemImage: "brain.head.profile", keywords: ["pomodoro", "focus"]) { [weak self] in self?.timers.startFocus() },
            PaletteCommand(id: "pillar.quit", title: "Quit Pillar", systemImage: "power", keywords: ["exit"]) { NSApp.terminate(nil) },
        ]
        viewModel.clipboardEnabled = { [weak self] in self?.registry.running.contains("clipboard") == true }
        viewModel.enableClipboard = { [weak self] in self?.settings.update { $0.moduleOverrides["clipboard"] = true } }
        viewModel.clipboardShortcuts = { [weak self] on in self?.setClipboardShortcuts(on) }
        viewModel.copyClipboardItem = { [weak self] in self?.clipboard.copyAgain($0) }
        viewModel.startTimer = { [weak self] in self?.startTimer(minutes: $0) }
        viewModel.startFocus = { [weak self] in self?.startFocus() }
        viewModel.weather.isEnabled = { [weak self] in self?.settings.settings.weatherEnabled == true }
        viewModel.weather.setEnabled = { [weak self] on in self?.settings.update { $0.weatherEnabled = on } }
        viewModel.claudeUsage.liveEnabled = { [weak self] in self?.settings.settings.claudeLiveLimits == true }
        viewModel.claudeUsage.setLiveEnabled = { [weak self] on in self?.settings.update { $0.claudeLiveLimits = on } }
        viewModel.openPalette = { [weak self] in self?.viewModel.collapse(); self?.palette.show() }
        viewModel.openSettings = { [weak self] in self?.showSettings() }
        if !palette.isHotKeyRegistered { log.warning("Could not register ⌃⌥K (already in use?)") }
    }

    func toggleIsland() { viewModel.toggleExpanded() }

    /// ⌘1–⌘9 copy the numbered clipboard rows, registered only while the Clipboard tab is open.
    private var clipboardHotKeys: [HotKey] = []

    private func setClipboardShortcuts(_ on: Bool) {
        clipboardHotKeys.forEach { $0.unregister() }
        clipboardHotKeys = []
        guard on else { return }
        let codes = [kVK_ANSI_1, kVK_ANSI_2, kVK_ANSI_3, kVK_ANSI_4, kVK_ANSI_5, kVK_ANSI_6, kVK_ANSI_7, kVK_ANSI_8, kVK_ANSI_9]
        for (i, code) in codes.enumerated() {
            if let key = HotKey(keyCode: code, modifiers: cmdKey, id: UInt32(100 + i), action: { [weak self] in
                self?.viewModel.copyClipboardRow(i)
            }) { clipboardHotKeys.append(key) }
        }
    }

    #if DEBUG
    /// `Pillar --snapshot <dir>` renders the settings window and the expanded island to PNGs and exits.
    /// Uses the view's own drawing, so it needs no screen-recording permission.
    private func runSnapshotIfRequested() {
        let args = CommandLine.arguments
        if args.contains(where: { $0.hasPrefix("--snapshot") }) {
            // Snapshots must never read or write the real clipboard history: detach persistence and empty the
            // in-memory copy the clipboard module restored at launch.
            viewModel.clipboard.onChange = nil
            for item in viewModel.clipboard.items { viewModel.clipboard.remove(id: item.id) }
        }
        if let sc = args.firstIndex(of: "--snapshot-scenes"), args.indices.contains(sc + 1) {
            DemoData.renderScenes(into: URL(fileURLWithPath: args[sc + 1], isDirectory: true), settings: settings,
                                  viewModel: viewModel, activities: activities)
            return
        }
        if let h = args.firstIndex(of: "--snapshot-home"), args.indices.contains(h + 1) {
            // Layout check with clearly fake weather data; the Claude card loads your real local logs.
            let tz = TimeZone.current, now = Date()
            let hours = (0..<4).map { WeatherForecast.Hour(time: now.addingTimeInterval(Double($0) * 3600), temperature: 8 + Double($0), code: [3, 61, 61, 0][$0], isDay: true) }
            let days = (0..<4).map { WeatherForecast.Day(date: now.addingTimeInterval(Double($0) * 86400), code: [3, 61, 0, 2][$0], high: 12 - Double($0), low: 5) }
            viewModel.weather.debugShow(WeatherForecast(temperature: 9, code: 3, isDay: true, high: 12, low: 5, hours: hours, days: days, timeZone: tz), place: "Sample city")
            viewModel.claudeUsage.reload()
            // Optional: --style notch|pill  --theme <name>  --lang en|fr  --tab <home|music|activity|clipboard|settings>
            let savedSettings = settings.settings   // snapshot flags must never leak into the saved preferences
            func flag(_ name: String) -> String? { args.firstIndex(of: name).flatMap { args.indices.contains($0 + 1) ? args[$0 + 1] : nil } }
            settings.update {
                if let v = flag("--style").flatMap(IslandStyle.init(rawValue:)) { $0.islandStyle = v }
                if let v = flag("--theme").flatMap(IslandTheme.init(rawValue:)) { $0.theme = v }
                if let v = flag("--scale").flatMap(Double.init) { $0.sizeScale = v }
                if let v = flag("--lang") { $0.language = v == "fr" ? .french : .english }
            }
            viewModel.settingsChanged()
            if let t = flag("--tab").flatMap(IslandTab.init(rawValue:)) { viewModel.tab = t }
            #if DEBUG
            if args.contains("--fake-limits") {
                viewModel.claudeUsage.injectPreview(ClaudeLimits(
                    fiveHour: LimitWindow(utilization: 37, resetsAt: Date().addingTimeInterval(2 * 3600 + 600)),
                    weekly: LimitWindow(utilization: 74, resetsAt: Date().addingTimeInterval(3 * 86_400))))
            }
            #endif
            if args.contains("--fake-track") {
                // Clearly fake sample track for layout checks (debug aid only).
                viewModel.nowPlaying.update(track: NowPlayingTrack(source: .spotify, title: "Sample Track", artist: "Sample Artist",
                                                                   duration: 181, state: args.contains("--paused") ? .paused : .playing, position: 34))
            }
            if let step = flag("--onboarding").flatMap(Int.init) { viewModel.startOnboarding(); viewModel.onboardingStep = step }
            viewModel.expandIfNeeded()
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(2))
                let size = viewModel.windowSize
                let view = IslandView(viewModel: viewModel)
                    .frame(width: size.width, height: size.height, alignment: .top)
                let renderer = ImageRenderer(content: view)
                renderer.scale = 2
                if let img = renderer.nsImage, let tiff = img.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff) {
                    try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: args[h + 1]))
                }
                settings.update { $0 = savedSettings }
                NSApp.terminate(nil)
            }
            return
        }
        if let c = args.firstIndex(of: "--snapshot-clipboard"), args.indices.contains(c + 1) {
            // Layout check with clearly fake clipboard entries (debug aid only).
            viewModel.clipboardEnabled = { true }
            viewModel.modulesChanged()
            viewModel.tab = .clipboard
            let img = NSImage(size: NSSize(width: 120, height: 120), flipped: false) { r in
                NSGradient(colors: [.systemBlue, .black])?.draw(in: r, angle: 45); return true
            }
            let png = NSBitmapImageRep(data: img.tiffRepresentation!)!.representation(using: .png, properties: [:])
            let store = viewModel.clipboard
            store.add(ClipboardItem(kind: .color, text: "#5E5CE6"))
            store.add(ClipboardItem(kind: .url, text: "https://example.com/plan", isPinned: true))
            let i = store.add(ClipboardItem(kind: .image, text: "Image 1280×720", imageData: png, sourceApp: "Preview"))
            store.setRecognizedText(id: i.id, "sample")
            store.add(ClipboardItem(kind: .text, text: "Design review notes — move the launch checklist to Thursday"))
            Task { @MainActor in
                let size = IslandGeometry.size(for: .expanded, notch: CGSize(width: 179, height: 32))
                // ImageRenderer cannot draw ScrollView/TextField, so the rows are laid out in a plain stack here.
                let rows = viewModel.clipboard.results()
                let view = VStack(alignment: .leading, spacing: 2) {
                    ForEach(Array(rows.enumerated()), id: \.element.id) { i, item in
                        ClipboardRow(item: item, number: i + 1, copied: false) {}
                    }
                }
                .padding(20)
                .frame(width: size.width, height: size.height, alignment: .top)
                .background(Color.black)
                .environment(\.colorScheme, .dark)
                let renderer = ImageRenderer(content: view)
                renderer.scale = 2
                if let img = renderer.nsImage, let tiff = img.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff) {
                    try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: args[c + 1]))
                }
                NSApp.terminate(nil)
            }
            return
        }
        if let m = args.firstIndex(of: "--snapshot-media"), args.indices.contains(m + 1) {
            // Renders the hover media card with a clearly fake sample track (debug aid only).
            let store = NowPlayingStore()
            store.update(track: NowPlayingTrack(source: .spotify, title: "Sample Track", artist: "Sample Artist",
                                                duration: 182, state: .playing, position: 106))
            let size = IslandGeometry.size(for: .media, notch: CGSize(width: 179, height: 32))
            let view = MediaBannerView(store: store, notch: CGSize(width: 179, height: 32))
                .frame(width: size.width, height: size.height, alignment: .top)
                .background(IslandShape(bottomRadius: 16).fill(Color.black))
                .environment(\.colorScheme, .dark)
            let renderer = ImageRenderer(content: view)
            renderer.scale = 2
            if let img = renderer.nsImage, let tiff = img.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff) {
                try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: args[m + 1]))
            }
            NSApp.terminate(nil)
            return
        }
        guard let i = args.firstIndex(of: "--snapshot"), args.indices.contains(i + 1) else { return }
        let dir = URL(fileURLWithPath: args[i + 1], isDirectory: true)
        Task { @MainActor in
            viewModel.toggleExpanded()
            try? await Task.sleep(for: .seconds(1.5))
            let png = { (view: NSView?, name: String) in Self.writePNG(view, to: dir.appendingPathComponent(name)) }
            png(windowController?.panelContentView, "island.png")
            NSApp.terminate(nil)
        }
    }

    private static func writePNG(_ view: NSView?, to url: URL) {
        guard let view, let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: url)
    }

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

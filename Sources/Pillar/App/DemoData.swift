#if DEBUG
import AppKit
import PillarCore
import SwiftUI

/// Fictional data and a scene renderer used to produce the README images. Debug builds only; nothing here
/// reads or writes real user data, and it never ships in a release build.
@MainActor
enum DemoData {
    static let lyricsLRC = """
    [00:00.00]♪
    [00:08.00]City lights are fading slow
    [00:12.50]Paper skies and neon glow
    [00:17.00]Hold the line, we're almost there
    [00:21.50]Stars are tangled in your hair
    [00:26.00]Take the long way home tonight
    [00:30.50]Everything is soft and bright
    [00:35.00]Let the engine hum along
    [00:39.50]This is where we both belong
    [00:44.00]Midnight drive, midnight drive
    [00:48.50]Feel the whole world come alive
    [00:53.00]Midnight drive, midnight drive
    [00:57.50]You and me and the open sky
    [01:02.00]♪
    """

    /// Original artwork: a synthwave sun over a striped horizon.
    static func artwork() -> NSImage {
        NSImage(size: NSSize(width: 600, height: 600), flipped: false) { r in
            NSGradient(colors: [NSColor(red: 0.10, green: 0.04, blue: 0.30, alpha: 1),
                                NSColor(red: 0.62, green: 0.14, blue: 0.55, alpha: 1),
                                NSColor(red: 1.0, green: 0.46, blue: 0.30, alpha: 1)],
                       atLocations: [0, 0.55, 1], colorSpace: .sRGB)?.draw(in: r, angle: 90)
            let sun = NSRect(x: 150, y: 190, width: 300, height: 300)
            NSGradient(colors: [NSColor(red: 1, green: 0.85, blue: 0.35, alpha: 1), NSColor(red: 1, green: 0.30, blue: 0.45, alpha: 1)])?
                .draw(in: NSBezierPath(ovalIn: sun), angle: 90)
            NSColor(red: 0.10, green: 0.04, blue: 0.30, alpha: 1).setFill()
            NSRect(x: 0, y: 0, width: 600, height: 230).fill()
            NSColor(red: 0.62, green: 0.14, blue: 0.55, alpha: 0.9).setFill()
            for i in 0..<7 { NSRect(x: 0, y: 24 + CGFloat(i) * 30, width: 600, height: 4 + CGFloat(i) * 0.8).fill() }
            return true
        }
    }

    static func lines() -> [LyricLine] { LRCParser.parse(lyricsLRC) }

    static func track(position: TimeInterval, playing: Bool = true) -> NowPlayingTrack {
        NowPlayingTrack(source: .spotify, title: "Midnight Drive", artist: "Neon Harbor", album: "Afterglow",
                        duration: 184, state: playing ? .playing : .paused, position: position, positionSampledAt: Date())
    }

    /// Everything except the clipboard, which `applyClipboard` fills separately.
    static func apply(to vm: IslandViewModel, position: TimeInterval = 24) {
        let now = Date()
        // Weather (fictional city).
        let hours = (0..<4).map { WeatherForecast.Hour(time: now.addingTimeInterval(Double($0) * 3600),
                                                       temperature: 21 + Double($0 == 3 ? -1 : $0), code: [1, 1, 2, 3][$0], isDay: true) }
        let days = (0..<4).map { WeatherForecast.Day(date: now.addingTimeInterval(Double($0) * 86400),
                                                     code: [1, 2, 3, 61][$0], high: 23 - Double($0), low: 13) }
        vm.weather.debugShow(WeatherForecast(temperature: 21, code: 1, isDay: true, high: 24, low: 13,
                                             hours: hours, days: days, timeZone: .current), place: "Cupertino")
        // Calendar.
        vm.calendar.debugSet(events: [
            .init(id: "1", title: "Design review", start: now.addingTimeInterval(-25 * 60), end: now.addingTimeInterval(35 * 60), isAllDay: false),
            .init(id: "2", title: "Team sync", start: now.addingTimeInterval(2 * 3600), end: now.addingTimeInterval(2.5 * 3600), isAllDay: false),
        ])
        // Claude usage (fictional numbers).
        let day = Calendar.current.startOfDay(for: now)
        let totals = [9, 14, 11, 22, 7, 18, 15].map { TokenUsage(input: $0 * 1_000_000, output: 0) }
        let summary = UsageSummary(
            today: TokenUsage(input: 15_000_000), last7Days: TokenUsage(input: 96_000_000),
            days: totals.enumerated().map { i, u in .init(day: Calendar.current.date(byAdding: .day, value: i - 6, to: day)!, usage: u) },
            byModel: [:], recordCount: 1, block: SessionBlock(start: now.addingTimeInterval(-3600), usage: TokenUsage(input: 4_200_000)))
        vm.claudeUsage.injectPreview(ClaudeLimits(
            fiveHour: LimitWindow(utilization: 42, resetsAt: now.addingTimeInterval(2 * 3600 + 41 * 60)),
            weekly: LimitWindow(utilization: 31, resetsAt: now.addingTimeInterval(3 * 86_400))), summary: summary)
        // Music.
        vm.nowPlaying.debugSet(track: track(position: position), artwork: artwork(), lyrics: lines())
        vm.settingsStore.update { $0.showLyrics = true }
    }

    static func applyClipboard(to vm: IslandViewModel) {
        vm.clipboardEnabled = { true }
        vm.modulesChanged()
        let png = NSBitmapImageRep(data: artwork().tiffRepresentation!)!.representation(using: .png, properties: [:])
        let store = vm.clipboard
        store.add(ClipboardItem(kind: .text, text: "Ship the launch checklist on Thursday", copiedAt: Date().addingTimeInterval(-60)))
        store.add(ClipboardItem(kind: .url, text: "https://example.com/roadmap", copiedAt: Date().addingTimeInterval(-180), isPinned: true))
        store.add(ClipboardItem(kind: .color, text: "#FF6F4E", copiedAt: Date().addingTimeInterval(-300)))
        let image = store.add(ClipboardItem(kind: .image, text: "Image 600×600", imageData: png, sourceApp: "Preview", copiedAt: Date().addingTimeInterval(-600)))
        store.setRecognizedText(id: image.id, "Midnight Drive")
        store.add(ClipboardItem(kind: .email, text: "hello@example.com", copiedAt: Date().addingTimeInterval(-900)))
    }

    // MARK: Scene renderer

    /// `Pillar --snapshot-scenes <dir>` writes the README scenes as PNGs and exits.
    static func renderScenes(into dir: URL, settings: SettingsStore, viewModel vm: IslandViewModel, activities: ActivityManager) {
        let saved = settings.settings
        GlassRendering.flat = true
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        apply(to: vm)
        applyClipboard(to: vm)
        Task { @MainActor in
            @MainActor func render(_ name: String) async {
                vm.nowPlaying.debugSet(track: track(position: positionForRender), artwork: artwork(), lyrics: lines())
                try? await Task.sleep(for: .milliseconds(700))
                let size = vm.windowSize
                let view = IslandView(viewModel: vm).frame(width: size.width, height: size.height, alignment: .top).environment(\.colorScheme, .dark)
                let renderer = ImageRenderer(content: view)
                renderer.scale = 2
                if let img = renderer.nsImage, let tiff = img.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff) {
                    try? rep.representation(using: .png, properties: [:])?.write(to: dir.appendingPathComponent(name + ".png"))
                }
            }
            @MainActor func scene(_ name: String, tab: IslandTab = .home, theme: IslandTheme = .midnight, style: IslandStyle = .automatic,
                       lang: AppLanguage = .english, position: TimeInterval = 24) async {
                positionForRender = position
                settings.update { $0.theme = theme; $0.islandStyle = style; $0.language = lang }
                vm.settingsChanged()
                vm.tab = tab
                vm.expandIfNeeded()
                await render(name)
            }
            await scene("home")
            await scene("music", tab: .music)
            for (i, p) in stride(from: 9.0, through: 56.0, by: 4.5).enumerated() { await scene(String(format: "lyrics-%02d", i), tab: .music, position: p) }
            await scene("clipboard", tab: .clipboard)
            for (name, theme) in [("ocean", IslandTheme.ocean), ("forest", .forest), ("sunset", .sunset), ("violet", .violet), ("graphite", .graphite)] {
                await scene("theme-" + name, theme: theme)
            }
            await scene("pill", style: .pill)
            await scene("french", lang: .french)
            settings.update { $0 = saved }
            NSApp.terminate(nil)
        }
    }

    nonisolated(unsafe) private static var positionForRender: TimeInterval = 24
}
#endif

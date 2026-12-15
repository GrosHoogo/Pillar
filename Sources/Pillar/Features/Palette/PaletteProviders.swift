import AppKit
import PillarCore

/// Launches installed applications. The app list is scanned once, lazily.
@MainActor
final class ApplicationsProvider: PaletteProvider {
    private struct App { let name: String; let url: URL }
    private var apps: [App]?

    func results(for query: String) -> [PaletteResult] {
        guard query.count >= 2 else { return [] }
        let list = apps ?? scan()
        apps = list
        return list.compactMap { app in
            FuzzyMatcher.score(query: query, candidate: app.name).map { score in
                PaletteResult(id: "app.\(app.url.path)", title: app.name, subtitle: "Application",
                              systemImage: "app", score: score + 20, iconFilePath: app.url.path) {
                    NSWorkspace.shared.openApplication(at: app.url, configuration: NSWorkspace.OpenConfiguration())
                }
            }
        }
    }

    private func scan() -> [App] {
        let dirs = ["/Applications", "/System/Applications", "/System/Applications/Utilities",
                    "/Applications/Utilities", NSHomeDirectory() + "/Applications"]
        var found: [String: App] = [:]
        for dir in dirs {
            let url = URL(fileURLWithPath: dir)
            let items = (try? FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: nil)) ?? []
            for item in items where item.pathExtension == "app" {
                found[item.path] = App(name: item.deletingPathExtension().lastPathComponent, url: item)
            }
        }
        return Array(found.values)
    }
}

/// Searches clipboard history. Activated by the `cb` / `clip` prefix to keep normal results uncluttered.
@MainActor
final class ClipboardProvider: PaletteProvider {
    private weak var module: ClipboardModule?
    private let isEnabled: () -> Bool
    init(module: ClipboardModule, isEnabled: @escaping () -> Bool) {
        self.module = module
        self.isEnabled = isEnabled
    }

    static func filter(from query: String) -> String? {
        let lower = query.lowercased()
        for prefix in ["clip", "cb"] {
            if lower == prefix { return "" }
            if lower.hasPrefix(prefix + " ") { return String(query.dropFirst(prefix.count + 1)) }
        }
        return nil
    }

    func results(for query: String) -> [PaletteResult] {
        guard isEnabled(), let module, let filter = Self.filter(from: query) else { return [] }
        var out: [PaletteResult] = []
        for (rank, item) in module.store.results(matching: filter).prefix(20).enumerated() {
            let title = item.kind == .image ? item.text : String(item.text.prefix(120)).replacingOccurrences(of: "\n", with: " ⏎ ")
            let base = 5_000 - rank
            out.append(PaletteResult(
                id: "clip.\(item.id)", title: (item.isPinned ? "📌 " : "") + title,
                subtitle: [item.kind.rawValue.capitalized, item.sourceApp].compactMap { $0 }.joined(separator: " · "),
                systemImage: Self.symbol(item.kind), score: base) { [weak module] in module?.copyAgain(item) })
            if item.kind == .url, let url = URL(string: item.text) {
                out.append(PaletteResult(id: "clip.open.\(item.id)", title: L10n.tr("Open %@", url.host ?? item.text), subtitle: "Smart action",
                                         systemImage: "safari", score: base - 500) { NSWorkspace.shared.open(url) })
            } else if item.kind == .email, let url = URL(string: "mailto:\(item.text)") {
                out.append(PaletteResult(id: "clip.mail.\(item.id)", title: L10n.tr("Write to %@", item.text), subtitle: "Smart action",
                                         systemImage: "envelope", score: base - 500) { NSWorkspace.shared.open(url) })
            }
        }
        return out
    }

    private static func symbol(_ kind: ClipboardKind) -> String {
        switch kind {
        case .text: "text.alignleft"
        case .url: "link"
        case .email: "envelope"
        case .color: "paintpalette"
        case .image: "photo"
        case .file: "doc"
        }
    }
}

/// User commands from `~/Library/Application Support/Pillar/commands.json` (URL/file targets only).
@MainActor
final class CustomCommandsProvider: PaletteProvider {
    static var fileURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Pillar/commands.json")
    }

    func results(for query: String) -> [PaletteResult] {
        guard !query.isEmpty, let data = try? Data(contentsOf: Self.fileURL) else { return [] }
        return CustomCommand.parse(data).compactMap { c in
            let best = ([c.title] + (c.keywords ?? [])).compactMap { FuzzyMatcher.score(query: query, candidate: $0) }.max()
            guard let best, let url = c.resolvedURL else { return nil }
            return PaletteResult(id: "custom.\(c.title)", title: c.title, subtitle: "Custom command",
                                 systemImage: "star", score: best + 15) { NSWorkspace.shared.open(url) }
        }
    }
}

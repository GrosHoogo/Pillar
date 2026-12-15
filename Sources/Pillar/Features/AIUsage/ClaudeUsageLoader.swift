import Foundation
import Observation
import PillarCore

/// Loads token usage from Claude Code's local transcripts on demand (never in the background).
@MainActor
@Observable
final class ClaudeUsageLoader {
    enum Phase: Equatable { case idle, loading, loaded(UsageSummary), unavailable(String) }
    private(set) var phase: Phase = .idle
    private(set) var lastUpdated: Date?

    /// Reloads only if the data is older than a minute (the island opens often).
    func reloadIfStale() {
        if let t = lastUpdated, Date().timeIntervalSince(t) < 60 { return }
        reload()
    }

    func reload() {
        guard phase != .loading else { return }
        phase = .loading
        Task {
            let result = await Task.detached(priority: .utility) { Self.load() }.value
            phase = result
            lastUpdated = Date()
        }
    }

    nonisolated private static func load() -> Phase {
        let root = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude/projects")
        guard FileManager.default.fileExists(atPath: root.path) else {
            return .unavailable("No Claude Code logs found at ~/.claude/projects.")
        }
        let cutoff = Date().addingTimeInterval(-8 * 86_400)
        guard let walker = FileManager.default.enumerator(
            at: root, includingPropertiesForKeys: [.contentModificationDateKey, .isRegularFileKey],
            options: [.skipsHiddenFiles]) else { return .unavailable("Could not read the Claude Code log folder.") }
        var records: [UsageRecord] = []
        for case let url as URL in walker where url.pathExtension == "jsonl" {
            let values = try? url.resourceValues(forKeys: [.contentModificationDateKey])
            guard (values?.contentModificationDate ?? .distantPast) >= cutoff,
                  let data = try? Data(contentsOf: url, options: .mappedIfSafe) else { continue }
            for line in data.split(separator: UInt8(ascii: "\n")) {
                if let r = ClaudeCodeLogParser.parse(line: Data(line)) { records.append(r) }
            }
        }
        return .loaded(UsageAggregator.summarize(records))
    }
}

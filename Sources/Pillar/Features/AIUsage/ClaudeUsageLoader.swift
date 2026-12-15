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

    /// Provider-reported limits (opt-in). `off` until the user connects.
    enum LimitsPhase: Equatable { case off, loading, loaded(ClaudeLimits), problem(ClaudeLimitsClient.Failure) }
    private(set) var limits: LimitsPhase = .off
    /// Wired by the app: whether the user opted in, and how to switch it on or off.
    @ObservationIgnored var liveEnabled: () -> Bool = { false }
    @ObservationIgnored var setLiveEnabled: (Bool) -> Void = { _ in }
    @ObservationIgnored private var limitsFetchedAt: Date?

    /// Opt in: the next fetch makes macOS ask for Keychain access to Claude Code's login.
    func connectLive() { setLiveEnabled(true); reloadLimits(force: true) }
    func disconnectLive() { setLiveEnabled(false); limits = .off }

    func reloadLimits(force: Bool = false) {
        #if DEBUG
        if previewLocked { return }
        #endif
        guard liveEnabled() else { limits = .off; return }
        if limits == .loading { return }
        if !force, let t = limitsFetchedAt, Date().timeIntervalSince(t) < 120, case .loaded = limits { return }
        if case .loaded = limits {} else { limits = .loading }
        Task {
            let result = await ClaudeLimitsClient.fetch()
            limitsFetchedAt = Date()
            switch result {
            case .success(let l): limits = .loaded(l)
            case .failure(let f):
                // Keep the last good numbers when only a refresh failed.
                if case .loaded = limits, f != .notSignedIn, f != .keychainDenied { break }
                limits = .problem(f)
            }
        }
    }

    #if DEBUG
    /// Debug aid for layout snapshots only; the values are obviously fake.
    func injectPreview(_ l: ClaudeLimits) { limits = .loaded(l); phase = Self.load(); previewLocked = true }
    @ObservationIgnored private var previewLocked = false
    #endif

    /// Reloads only if the data is older than a minute (the island opens often).
    func reloadIfStale() {
        #if DEBUG
        if previewLocked { return }
        #endif
        if let t = lastUpdated, Date().timeIntervalSince(t) < 60 { reloadLimits(); return }
        reload()
    }

    func reload() {
        #if DEBUG
        if previewLocked { return }
        #endif
        reloadLimits()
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

import AppKit
import Observation
import ApplicationServices
import os
import PillarCore

enum AutomationStatus { case unknown, granted, denied }

/// Observable state for the Now Playing card plus playback control.
@MainActor
@Observable
final class NowPlayingStore {
    private(set) var track: NowPlayingTrack?
    private(set) var artwork: NSImage?
    private(set) var automation: AutomationStatus = .unknown

    let lyrics = LyricsStore()
    /// Wired by the app: whether the user opted in to lyrics.
    /// Called when a track becomes available/unavailable (drives the hover media card).
    @ObservationIgnored var onAvailabilityChanged: (Bool) -> Void = { _ in }
    @ObservationIgnored var lyricsEnabled: () -> Bool = { false }

    @ObservationIgnored private var artworkTask: Task<Void, Never>?
    @ObservationIgnored private var artworkKey: String?

    func update(track: NowPlayingTrack?) {
        let previousID = self.track?.trackID ?? self.track?.title
        let wasAvailable = self.track != nil
        self.track = track
        if wasAvailable != (track != nil) { onAvailabilityChanged(track != nil) }
        guard let track else { artwork = nil; artworkKey = nil; return }
        // Learn the saved Automation permission silently, so the "Enable controls" hint is not shown
        // again after every launch once the user has allowed it.
        if automation != .granted { applyProbe(for: track.source) }
        let key = track.trackID ?? track.title
        if key != previousID || artworkKey != key { loadArtwork(for: track, key: key); refreshLyricsSetting() }
        if automation == .granted, track.position == nil { refreshPosition() }
    }

    #if DEBUG
    /// Debug aid for README renders only.
    func debugSet(track: NowPlayingTrack, artwork: NSImage, lyrics lines: [LyricLine]) {
        self.track = track
        self.artwork = artwork
        lyrics.debugSet(lines)
        automation = .granted
    }
    #endif

    func refreshLyricsSetting() {
        if lyricsEnabled(), let track { lyrics.load(for: track) } else { lyrics.clear() }
    }

    // MARK: Control (requires macOS Automation permission for the player app)

    /// True when transport controls cannot reach the player (Automation denied and no Accessibility fallback).
    private(set) var controlsBlocked = false

    func send(_ command: PlayerCommand) {
        guard let track, isRunning(track.source) else { return }
        // 1. AppleScript (needs Automation; the first call shows the macOS prompt).
        if automation != .denied {
            let result = AppleScriptRunner.run(command.appleScript(for: track.source))
            apply(result.status)
            Self.log.info("command \(String(describing: command), privacy: .public) via AppleScript: \(String(describing: result.status), privacy: .public)")
            if result.status == .ok {
                controlsBlocked = false
                if case .seek(let t) = command {
                    self.track?.position = t
                    self.track?.positionSampledAt = Date()
                }
                return
            }
        }
        // 2. Play/pause/next/previous can fall back to the system media keys (needs Accessibility).
        if let key = command.mediaKey, MediaKeyPoster.post(key) {
            controlsBlocked = false
            Self.log.info("command \(String(describing: command), privacy: .public) via media key")
            return
        }
        controlsBlocked = true
        Self.log.error("command \(String(describing: command), privacy: .public) blocked: no Automation or Accessibility permission")
    }

    func openAutomationSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation") {
            NSWorkspace.shared.open(url)
        }
    }

    private static let log = Logger(subsystem: "app.pillar.Pillar", category: "nowplaying")

    /// Triggers the one-time macOS permission prompt with a harmless read-only script.
    func requestControlPermission() {
        guard let track, isRunning(track.source) else { return }
        let result = AppleScriptRunner.run("tell application \"\(track.source.appName)\" to return player state as text")
        apply(result.status)
        if automation == .granted, let t = self.track {
            refreshPosition()
            loadArtwork(for: t, key: t.trackID ?? t.title)
        }
    }

    @ObservationIgnored private var probing = false
    @ObservationIgnored private var lastProbe: Date = .distantPast

    /// Reads the current Automation permission for the player without ever showing a prompt.
    /// The system call can block, so it runs off the main thread and is throttled.
    private func applyProbe(for source: NowPlayingSource) {
        guard !probing, Date().timeIntervalSince(lastProbe) > 20 else { return }
        probing = true
        lastProbe = Date()
        let bundleID = source.bundleIdentifier
        let name = source.appName
        Task { [weak self] in
            let probed = await Task.detached(priority: .utility) { AutomationProbe.status(bundleID: bundleID) }.value
            guard let self else { return }
            self.probing = false
            Self.log.info("automation probe for \(name, privacy: .public): \(String(describing: probed), privacy: .public)")
            guard probed != .unknown, probed != self.automation else { return }
            self.automation = probed
            if probed == .granted {
                self.controlsBlocked = false
                if let t = self.track {
                    self.refreshPosition()
                    self.loadArtwork(for: t, key: t.trackID ?? t.title)
                }
            }
        }
    }

    private func apply(_ status: AppleScriptRunner.Status) {
        switch status {
        case .ok: automation = .granted
        case .notAuthorized: automation = .denied
        case .failed: break
        }
    }

    private func refreshPosition() {
        guard let track, isRunning(track.source) else { return }
        let r = AppleScriptRunner.run("tell application \"\(track.source.appName)\" to return (player position as integer)")
        apply(r.status)
        if let value = r.descriptor?.int32Value, r.status == .ok {
            self.track?.position = TimeInterval(value)
            self.track?.positionSampledAt = Date()
        }
    }

    private func isRunning(_ source: NowPlayingSource) -> Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: source.bundleIdentifier).isEmpty
    }

    // MARK: Artwork

    private func loadArtwork(for track: NowPlayingTrack, key: String) {
        artworkTask?.cancel()
        artwork = nil
        artworkKey = key
        switch track.source {
        case .spotify:
            // Public oEmbed endpoint: no Spotify account and no Automation permission required.
            if let oembed = NowPlayingOnline.spotifyOEmbedURL(trackID: track.trackID) {
                artworkTask = Task { [weak self] in
                    guard let (meta, _) = try? await URLSession.shared.data(from: oembed),
                          let thumb = NowPlayingOnline.spotifyThumbnail(fromOEmbed: meta),
                          let (data, _) = try? await URLSession.shared.data(from: thumb),
                          !Task.isCancelled, let image = NSImage(data: data) else { return }
                    if self?.artworkKey == key { self?.artwork = image }
                }
            } else if automation == .granted, isRunning(.spotify) {
                let r = AppleScriptRunner.run("tell application \"Spotify\" to return artwork url of current track")
                guard r.status == .ok, let s = r.descriptor?.stringValue, let url = URL(string: s), url.scheme == "https" else { return }
                artworkTask = Task { [weak self] in
                    guard let (data, _) = try? await URLSession.shared.data(from: url),
                          !Task.isCancelled, let image = NSImage(data: data) else { return }
                    if self?.artworkKey == key { self?.artwork = image }
                }
            }
        case .appleMusic:
            // Apple Music publishes no artwork URL; reading it needs Automation permission.
            guard automation == .granted, isRunning(.appleMusic) else { return }
            let r = AppleScriptRunner.run("tell application \"Music\" to return raw data of artwork 1 of current track")
            if r.status == .ok, let data = r.descriptor?.data, let image = NSImage(data: data) { artwork = image }
        }
    }
}

/// Synced lyrics from lrclib.net, fetched only when the user opts in.
@MainActor
@Observable
final class LyricsStore {
    enum Phase: Equatable { case off, loading, loaded([LyricLine]), notFound }
    private(set) var phase: Phase = .off

    @ObservationIgnored private var key: String?
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var cache: [String: [LyricLine]] = [:]

    func clear() {
        task?.cancel()
        key = nil
        phase = .off
    }

    #if DEBUG
    func debugSet(_ lines: [LyricLine]) { phase = .loaded(lines) }
    #endif

    func load(for track: NowPlayingTrack) {
        let k = track.trackID ?? (track.title + "|" + track.artist)
        if k == key, phase != .off { return }
        key = k
        task?.cancel()
        if let cached = cache[k] { phase = .loaded(cached); return }
        guard let url = NowPlayingOnline.lrclibURL(artist: track.artist, title: track.title, album: track.album, duration: track.duration) else {
            phase = .notFound
            return
        }
        phase = .loading
        task = Task { [weak self] in
            var request = URLRequest(url: url)
            request.setValue("Pillar/0.1 (macOS)", forHTTPHeaderField: "User-Agent")
            request.timeoutInterval = 10
            let data = try? await URLSession.shared.data(for: request).0
            guard !Task.isCancelled, let self, self.key == k else { return }
            if let data, let lines = NowPlayingOnline.syncedLyrics(fromLRCLIB: data) {
                self.cache[k] = lines
                self.phase = .loaded(lines)
            } else {
                self.phase = .notFound
            }
        }
    }
}

/// Thin wrapper over `NSAppleScript` that classifies the common failure modes.
@MainActor
/// Silent check of the macOS Automation (Apple Events) permission for a running app.
enum AutomationProbe {
    nonisolated static func status(bundleID: String) -> AutomationStatus {
        guard !NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).isEmpty else { return .unknown }
        let target = NSAppleEventDescriptor(bundleIdentifier: bundleID)
        guard let desc = target.aeDesc else { return .unknown }
        // askUserIfNeeded: false → never prompts; only reports what the user already decided.
        let result = AEDeterminePermissionToAutomateTarget(desc, typeWildCard, typeWildCard, false)
        switch result {
        case noErr: return .granted
        case OSStatus(errAEEventNotPermitted): return .denied
        default: return .unknown   // not decided yet (-1744) or app not reachable
        }
    }
}

enum AppleScriptRunner {
    enum Status { case ok, notAuthorized, failed }

    static func run(_ source: String) -> (status: Status, descriptor: NSAppleEventDescriptor?) {
        guard let script = NSAppleScript(source: source) else { return (.failed, nil) }
        var error: NSDictionary?
        let result = script.executeAndReturnError(&error)
        if let error {
            let code = error[NSAppleScript.errorNumber] as? Int
            return (code == -1743 ? .notAuthorized : .failed, nil)
        }
        return (.ok, result)
    }
}

extension PlayerCommand {
    /// NX_KEYTYPE_PLAY / NEXT / PREVIOUS for the commands the system media keys can express.
    var mediaKey: Int32? {
        switch self {
        case .playPause: 16
        case .next: 17
        case .previous: 18
        default: nil
        }
    }
}

/// Posts a system media key press, which macOS routes to the current Now Playing app.
/// Needs the Accessibility permission (public CGEvent API).
enum MediaKeyPoster {
    @discardableResult
    static func post(_ key: Int32) -> Bool {
        guard AXIsProcessTrusted() else { return false }
        for down in [true, false] {
            let state: Int32 = down ? 0xA : 0xB
            let data1 = Int((key << 16) | (state << 8))
            let event = NSEvent.otherEvent(with: .systemDefined, location: .zero,
                                           modifierFlags: NSEvent.ModifierFlags(rawValue: UInt(state) << 8),
                                           timestamp: 0, windowNumber: 0, context: nil,
                                           subtype: 8, data1: data1, data2: -1)
            event?.cgEvent?.post(tap: .cghidEventTap)
        }
        return true
    }
}

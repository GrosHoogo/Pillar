import AppKit
import Observation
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
        let key = track.trackID ?? track.title
        if key != previousID || artworkKey != key { loadArtwork(for: track, key: key); refreshLyricsSetting() }
        if automation == .granted, track.position == nil { refreshPosition() }
    }

    func refreshLyricsSetting() {
        if lyricsEnabled(), let track { lyrics.load(for: track) } else { lyrics.clear() }
    }

    // MARK: Control (requires macOS Automation permission for the player app)

    func send(_ command: PlayerCommand) {
        guard let track, isRunning(track.source) else { return }
        let result = AppleScriptRunner.run(command.appleScript(for: track.source))
        apply(result.status)
        if case .seek(let t) = command {
            self.track?.position = t
            self.track?.positionSampledAt = Date()
        }
    }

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

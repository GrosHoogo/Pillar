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

    @ObservationIgnored private var artworkTask: Task<Void, Never>?
    @ObservationIgnored private var artworkKey: String?

    func update(track: NowPlayingTrack?) {
        let previousID = self.track?.trackID ?? self.track?.title
        self.track = track
        guard let track else { artwork = nil; artworkKey = nil; return }
        let key = track.trackID ?? track.title
        if key != previousID || artworkKey != key { loadArtwork(for: track, key: key) }
        if automation == .granted, track.position == nil { refreshPosition() }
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
        guard automation == .granted, isRunning(track.source) else { return }
        switch track.source {
        case .appleMusic:
            let r = AppleScriptRunner.run("tell application \"Music\" to return raw data of artwork 1 of current track")
            if r.status == .ok, let data = r.descriptor?.data, let image = NSImage(data: data) { artwork = image }
        case .spotify:
            let r = AppleScriptRunner.run("tell application \"Spotify\" to return artwork url of current track")
            guard r.status == .ok, let s = r.descriptor?.stringValue, let url = URL(string: s), url.scheme == "https" else { return }
            artworkTask = Task { [weak self] in
                guard let (data, _) = try? await URLSession.shared.data(from: url),
                      !Task.isCancelled, let image = NSImage(data: data) else { return }
                if self?.artworkKey == key { self?.artwork = image }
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

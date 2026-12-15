import Foundation

public enum NowPlayingSource: String, Codable, Sendable, CaseIterable {
    case appleMusic, spotify

    public var appName: String {
        switch self {
        case .appleMusic: "Music"
        case .spotify: "Spotify"
        }
    }

    public var bundleIdentifier: String {
        switch self {
        case .appleMusic: "com.apple.Music"
        case .spotify: "com.spotify.client"
        }
    }
}

public enum PlaybackState: String, Codable, Sendable { case playing, paused, stopped }

public struct NowPlayingTrack: Equatable, Sendable {
    public var source: NowPlayingSource
    public var title: String
    public var artist: String
    public var album: String
    public var duration: TimeInterval?
    public var state: PlaybackState
    /// Last known playhead position and when it was sampled (for interpolation while playing).
    public var position: TimeInterval?
    public var positionSampledAt: Date
    public var trackID: String?

    public init(source: NowPlayingSource, title: String, artist: String = "", album: String = "",
                duration: TimeInterval? = nil, state: PlaybackState, position: TimeInterval? = nil,
                positionSampledAt: Date = Date(), trackID: String? = nil) {
        self.source = source
        self.title = title
        self.artist = artist
        self.album = album
        self.duration = duration
        self.state = state
        self.position = position
        self.positionSampledAt = positionSampledAt
        self.trackID = trackID
    }

    public var isPlaying: Bool { state == .playing }

    /// Current playhead, interpolated while playing and clamped to the duration. `nil` if unknown.
    public func currentPosition(at date: Date = Date()) -> TimeInterval? {
        guard let position else { return nil }
        var p = position
        if isPlaying { p += max(date.timeIntervalSince(positionSampledAt), 0) }
        if let duration { p = min(p, duration) }
        return max(p, 0)
    }

    public func progress(at date: Date = Date()) -> Double? {
        guard let duration, duration > 0, let p = currentPosition(at: date) else { return nil }
        return min(max(p / duration, 0), 1)
    }
}

/// Parses the distributed notifications posted by Music and Spotify (no permissions required).
public enum NowPlayingParser {
    public static let appleMusicNotification = "com.apple.Music.playerInfo"
    public static let spotifyNotification = "com.spotify.client.PlaybackStateChanged"

    public static func source(forNotification name: String) -> NowPlayingSource? {
        switch name {
        case appleMusicNotification: .appleMusic
        case spotifyNotification: .spotify
        default: nil
        }
    }

    /// Returns `nil` if the payload is not a usable track (e.g. player stopped).
    public static func parse(source: NowPlayingSource, userInfo: [String: Any], now: Date = Date()) -> NowPlayingTrack? {
        guard let stateString = userInfo["Player State"] as? String else { return nil }
        let state: PlaybackState
        switch stateString.lowercased() {
        case "playing": state = .playing
        case "paused": state = .paused
        default: return nil
        }
        guard let title = userInfo["Name"] as? String, !title.isEmpty else { return nil }

        func number(_ key: String) -> Double? {
            if let n = userInfo[key] as? NSNumber { return n.doubleValue }
            if let d = userInfo[key] as? Double { return d }
            if let i = userInfo[key] as? Int { return Double(i) }
            return nil
        }

        var duration: TimeInterval?
        var position: TimeInterval?
        var id: String?
        switch source {
        case .appleMusic:
            duration = number("Total Time").map { $0 / 1000 }
            id = (userInfo["Persistent ID"] as? NSNumber)?.stringValue ?? userInfo["Persistent ID"] as? String
        case .spotify:
            duration = number("Duration").map { $0 / 1000 }
            position = number("Playback Position")
            id = userInfo["Track ID"] as? String
        }
        if let d = duration, d <= 0 { duration = nil }
        return NowPlayingTrack(
            source: source, title: title,
            artist: userInfo["Artist"] as? String ?? "",
            album: userInfo["Album"] as? String ?? "",
            duration: duration, state: state, position: position, positionSampledAt: now, trackID: id)
    }
}

public enum PlayerCommand: Equatable, Sendable {
    case playPause, next, previous
    case seek(TimeInterval)
    case setShuffle(Bool)

    /// AppleScript to run against the (already running) player application.
    public func appleScript(for source: NowPlayingSource) -> String {
        let app = source.appName
        switch self {
        case .playPause: return "tell application \"\(app)\" to playpause"
        case .next: return "tell application \"\(app)\" to next track"
        case .previous: return "tell application \"\(app)\" to previous track"
        case .seek(let t): return "tell application \"\(app)\" to set player position to \(max(Int(t), 0))"
        case .setShuffle(let on): return "tell application \"\(app)\" to set shuffling to \(on ? "true" : "false")"
        }
    }
}

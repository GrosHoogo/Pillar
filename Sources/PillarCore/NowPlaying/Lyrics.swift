import Foundation

public struct LyricLine: Equatable, Sendable {
    public var time: TimeInterval
    public var text: String
}

/// Parses synced lyrics in LRC format (`[mm:ss.xx] line`).
public enum LRCParser {
    public static func parse(_ lrc: String) -> [LyricLine] {
        var lines: [LyricLine] = []
        for raw in lrc.split(whereSeparator: \.isNewline) {
            var rest = Substring(raw)
            var stamps: [TimeInterval] = []
            while rest.first == "[", let close = rest.firstIndex(of: "]") {
                let tag = rest[rest.index(after: rest.startIndex)..<close]
                if let t = timestamp(String(tag)) { stamps.append(t) } else { stamps = []; break }
                rest = rest[rest.index(after: close)...]
            }
            let text = rest.trimmingCharacters(in: .whitespaces)
            for t in stamps { lines.append(LyricLine(time: t, text: text)) }
        }
        return lines.sorted { $0.time < $1.time }
    }

    private static func timestamp(_ s: String) -> TimeInterval? {
        let parts = s.split(separator: ":")
        guard parts.count == 2, let m = Double(parts[0]), let sec = Double(parts[1]), m >= 0, sec >= 0 else { return nil }
        return m * 60 + sec
    }

    /// Index of the line being sung at `time`, or `nil` before the first line.
    public static func currentIndex(in lines: [LyricLine], at time: TimeInterval) -> Int? {
        var result: Int?
        for (i, l) in lines.enumerated() { if l.time <= time { result = i } else { break } }
        return result
    }
}

/// URL builders and response parsing for the optional online helpers (LRCLIB lyrics, Spotify artwork).
public enum NowPlayingOnline {
    public static func lrclibURL(artist: String, title: String, album: String, duration: TimeInterval?) -> URL? {
        var c = URLComponents(string: "https://lrclib.net/api/get")
        var items = [URLQueryItem(name: "artist_name", value: artist), URLQueryItem(name: "track_name", value: title)]
        if !album.isEmpty { items.append(URLQueryItem(name: "album_name", value: album)) }
        if let d = duration { items.append(URLQueryItem(name: "duration", value: String(Int(d.rounded())))) }
        c?.queryItems = items
        return c?.url
    }

    public static func syncedLyrics(fromLRCLIB data: Data) -> [LyricLine]? {
        guard let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let lrc = obj["syncedLyrics"] as? String else { return nil }
        let lines = LRCParser.parse(lrc)
        return lines.isEmpty ? nil : lines
    }

    /// `spotify:track:<22 base62 chars>` → public oEmbed endpoint (no account or permission needed).
    public static func spotifyOEmbedURL(trackID: String?) -> URL? {
        guard let id = trackID, id.range(of: #"^spotify:track:[A-Za-z0-9]{22}$"#, options: .regularExpression) != nil else { return nil }
        var c = URLComponents(string: "https://open.spotify.com/oembed")
        c?.queryItems = [URLQueryItem(name: "url", value: id)]
        return c?.url
    }

    /// Accepts only https thumbnails hosted on Spotify's image CDNs.
    public static func spotifyThumbnail(fromOEmbed data: Data) -> URL? {
        guard let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let s = obj["thumbnail_url"] as? String, let url = URL(string: s), url.scheme == "https",
              let host = url.host, host.hasSuffix(".scdn.co") || host.hasSuffix(".spotifycdn.com") else { return nil }
        return url
    }
}

using System.Globalization;
using System.Text.Json;
using System.Text.RegularExpressions;

namespace Pillar.Core.NowPlaying;

public sealed record LyricLine(double Time, string Text);

/// <summary>Parses synced lyrics in LRC format (<c>[mm:ss.xx] line</c>).</summary>
public static class LrcParser
{
    public static IReadOnlyList<LyricLine> Parse(string lrc)
    {
        var lines = new List<LyricLine>();
        foreach (var raw in lrc.Split(new[] { "\r\n", "\n", "\r" }, StringSplitOptions.None))
        {
            var rest = raw;
            var stamps = new List<double>();
            while (rest.StartsWith('[') && rest.IndexOf(']') is var close and > 0)
            {
                if (Timestamp(rest[1..close]) is { } t) stamps.Add(t); else { stamps.Clear(); break; }
                rest = rest[(close + 1)..];
            }
            var text = rest.Trim();
            foreach (var t in stamps) lines.Add(new LyricLine(t, text));
        }
        return lines.OrderBy(l => l.Time).ToList();
    }

    private static double? Timestamp(string s)
    {
        var parts = s.Split(':');
        if (parts.Length != 2) return null;
        if (!double.TryParse(parts[0], NumberStyles.Float, CultureInfo.InvariantCulture, out var m)
            || !double.TryParse(parts[1], NumberStyles.Float, CultureInfo.InvariantCulture, out var sec)
            || m < 0 || sec < 0) return null;
        return m * 60 + sec;
    }

    /// <summary>Index of the line being sung at <paramref name="time"/>, or null before the first line.</summary>
    public static int? CurrentIndex(IReadOnlyList<LyricLine> lines, double time)
    {
        int? result = null;
        for (var i = 0; i < lines.Count; i++) { if (lines[i].Time <= time) result = i; else break; }
        return result;
    }
}

/// <summary>URL builders and response parsing for the optional LRCLIB lyrics lookup.</summary>
public static class NowPlayingOnline
{
    public static Uri LrclibUrl(string artist, string title, string album, double? durationSeconds)
    {
        var query = $"artist_name={Uri.EscapeDataString(artist)}&track_name={Uri.EscapeDataString(title)}";
        if (!string.IsNullOrEmpty(album)) query += $"&album_name={Uri.EscapeDataString(album)}";
        if (durationSeconds is { } d) query += $"&duration={(int)Math.Round(d, MidpointRounding.AwayFromZero)}";
        return new Uri($"https://lrclib.net/api/get?{query}");
    }

    public static IReadOnlyList<LyricLine>? SyncedLyrics(string json)
    {
        try
        {
            using var doc = JsonDocument.Parse(json);
            if (doc.RootElement.ValueKind != JsonValueKind.Object
                || !doc.RootElement.TryGetProperty("syncedLyrics", out var v) || v.ValueKind != JsonValueKind.String) return null;
            var lines = LrcParser.Parse(v.GetString() ?? "");
            return lines.Count == 0 ? null : lines;
        }
        catch (JsonException) { return null; }
    }
}

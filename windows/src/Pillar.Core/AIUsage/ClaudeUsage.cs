using System.Globalization;
using System.Text.Json;

namespace Pillar.Core.AIUsage;

public readonly record struct TokenUsage(long Input = 0, long Output = 0, long CacheCreation = 0, long CacheRead = 0)
{
    public long Total => Input + Output + CacheCreation + CacheRead;
    public static TokenUsage operator +(TokenUsage a, TokenUsage b) =>
        new(a.Input + b.Input, a.Output + b.Output, a.CacheCreation + b.CacheCreation, a.CacheRead + b.CacheRead);
}

public sealed record UsageRecord(DateTimeOffset Date, string? Model, TokenUsage Usage, string? Key);

/// <summary>
/// Parses Claude Code's local JSONL transcripts (<c>~/.claude/projects/**/*.jsonl</c>). Only token counts are read; prompts and
/// responses are never inspected or stored. The log format is not a public contract, so unknown lines are skipped.
/// </summary>
public static class ClaudeCodeLogParser
{
    public static UsageRecord? Parse(string line)
    {
        try
        {
            using var doc = JsonDocument.Parse(line);
            var root = doc.RootElement;
            if (root.ValueKind != JsonValueKind.Object) return null;
            if (!root.TryGetProperty("timestamp", out var ts) || ts.ValueKind != JsonValueKind.String) return null;
            if (!DateTimeOffset.TryParse(ts.GetString(), CultureInfo.InvariantCulture, DateTimeStyles.AssumeUniversal, out var when)) return null;
            if (!root.TryGetProperty("message", out var message) || message.ValueKind != JsonValueKind.Object) return null;
            if (!message.TryGetProperty("usage", out var usage) || usage.ValueKind != JsonValueKind.Object) return null;
            long N(string k) => usage.TryGetProperty(k, out var v) && v.ValueKind == JsonValueKind.Number && v.TryGetInt64(out var n) ? n : 0;
            var tokens = new TokenUsage(N("input_tokens"), N("output_tokens"), N("cache_creation_input_tokens"), N("cache_read_input_tokens"));
            if (tokens.Total <= 0) return null;
            string? key = null;
            if (message.TryGetProperty("id", out var id) && id.ValueKind == JsonValueKind.String &&
                root.TryGetProperty("requestId", out var req) && req.ValueKind == JsonValueKind.String)
                key = id.GetString() + ":" + req.GetString();
            var model = message.TryGetProperty("model", out var m) && m.ValueKind == JsonValueKind.String ? m.GetString() : null;
            return new UsageRecord(when, model, tokens, key);
        }
        catch (JsonException) { return null; }
    }
}

/// <summary>An estimated 5-hour usage window reconstructed from local logs (start rounded down to the hour).</summary>
public sealed record SessionBlock(DateTimeOffset Start, TokenUsage Usage)
{
    public static readonly TimeSpan Length = TimeSpan.FromHours(5);
    public DateTimeOffset End => Start + Length;
}

public sealed record UsageDay(DateTime Day, TokenUsage Usage);

public sealed record UsageSummary
{
    public TokenUsage Today { get; init; }
    public TokenUsage Last7Days { get; init; }
    public IReadOnlyList<UsageDay> Days { get; init; } = Array.Empty<UsageDay>();
    public IReadOnlyDictionary<string, TokenUsage> ByModel { get; init; } = new Dictionary<string, TokenUsage>();
    public int RecordCount { get; init; }
    public SessionBlock? Block { get; init; }
}

public static class UsageAggregator
{
    /// <summary>Deduplicates by key, then totals today, the last 7 days (including today) and per day / model.</summary>
    public static UsageSummary Summarize(IEnumerable<UsageRecord> records, DateTimeOffset now, TimeZoneInfo? zone = null)
    {
        zone ??= TimeZoneInfo.Local;
        var seen = new HashSet<string>();
        var perDay = new Dictionary<DateTime, TokenUsage>();
        var byModel = new Dictionary<string, TokenUsage>();
        var unique = new List<UsageRecord>();
        var today = TimeZoneInfo.ConvertTime(now, zone).Date;
        var weekStart = today.AddDays(-6);
        TokenUsage todayUsage = default, week = default;
        foreach (var r in records)
        {
            if (r.Key is { } k && !seen.Add(k)) continue;
            unique.Add(r);
            var day = TimeZoneInfo.ConvertTime(r.Date, zone).Date;
            if (day < weekStart || day > today) continue;
            perDay[day] = (perDay.TryGetValue(day, out var d) ? d : default) + r.Usage;
            week += r.Usage;
            if (day == today) todayUsage += r.Usage;
            if (r.Model is { } m) byModel[m] = (byModel.TryGetValue(m, out var u) ? u : default) + r.Usage;
        }
        var days = Enumerable.Range(0, 7).Select(i => { var d = weekStart.AddDays(i); return new UsageDay(d, perDay.TryGetValue(d, out var u) ? u : default); }).ToList();
        return new UsageSummary { Today = todayUsage, Last7Days = week, Days = days, ByModel = byModel, RecordCount = unique.Count, Block = CurrentBlock(unique, now) };
    }

    /// <summary>Groups records into 5-hour windows (a new one starts at the first record after the previous ended) and returns the open one.</summary>
    public static SessionBlock? CurrentBlock(IEnumerable<UsageRecord> records, DateTimeOffset now)
    {
        SessionBlock? current = null;
        foreach (var r in records.OrderBy(r => r.Date))
        {
            if (current is not null && r.Date < current.End) current = current with { Usage = current.Usage + r.Usage };
            else
            {
                var utc = r.Date.ToUniversalTime();
                current = new SessionBlock(new DateTimeOffset(utc.Year, utc.Month, utc.Day, utc.Hour, 0, 0, TimeSpan.Zero), r.Usage);
            }
        }
        return current is not null && now < current.End ? current : null;
    }
}

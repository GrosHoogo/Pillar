using System.Globalization;
using System.Text.Json;

namespace Pillar.Core.AIUsage;

/// <summary>One rate-limit window reported by Anthropic (for example the 5-hour or the weekly window).</summary>
public sealed record LimitWindow(double Utilization, DateTimeOffset? ResetsAt)
{
    public double Fraction => Math.Clamp(Utilization / 100, 0, 1);
}

public sealed record ClaudeLimits(LimitWindow? FiveHour, LimitWindow? Weekly, LimitWindow? WeeklyOpus, LimitWindow? WeeklySonnet,
    string? Plan, DateTimeOffset FetchedAt)
{
    public bool IsEmpty => FiveHour is null && Weekly is null && WeeklyOpus is null && WeeklySonnet is null;
}

public sealed record ClaudeCredentials(string AccessToken, DateTimeOffset? ExpiresAt, string? Plan);

/// <summary>
/// Parses the credentials Claude Code stores in <c>~/.claude/.credentials.json</c> on Windows and the usage response.
/// Neither format is a documented public contract: every field is optional and unknown fields are ignored.
/// </summary>
public static class ClaudeLimitsParser
{
    public static ClaudeCredentials? Credentials(string json)
    {
        try
        {
            using var doc = JsonDocument.Parse(json);
            if (!doc.RootElement.TryGetProperty("claudeAiOauth", out var oauth) || oauth.ValueKind != JsonValueKind.Object) return null;
            if (!oauth.TryGetProperty("accessToken", out var t) || t.ValueKind != JsonValueKind.String || string.IsNullOrEmpty(t.GetString())) return null;
            DateTimeOffset? expires = oauth.TryGetProperty("expiresAt", out var e) && e.ValueKind == JsonValueKind.Number && e.TryGetDouble(out var ms)
                ? DateTimeOffset.FromUnixTimeMilliseconds((long)ms) : null;
            var plan = oauth.TryGetProperty("subscriptionType", out var p) && p.ValueKind == JsonValueKind.String ? p.GetString() : null;
            return new ClaudeCredentials(t.GetString()!, expires, plan);
        }
        catch (JsonException) { return null; }
    }

    public static ClaudeLimits? Limits(string json, string? plan, DateTimeOffset now)
    {
        try
        {
            using var doc = JsonDocument.Parse(json);
            var r = doc.RootElement;
            if (r.ValueKind != JsonValueKind.Object) return null;
            var limits = new ClaudeLimits(Window(r, "five_hour"), Window(r, "seven_day"), Window(r, "seven_day_opus"), Window(r, "seven_day_sonnet"), plan, now);
            return limits.IsEmpty ? null : limits;
        }
        catch (JsonException) { return null; }
    }

    private static LimitWindow? Window(JsonElement root, string name)
    {
        if (!root.TryGetProperty(name, out var w) || w.ValueKind != JsonValueKind.Object) return null;
        if (!w.TryGetProperty("utilization", out var u) || u.ValueKind != JsonValueKind.Number) return null;
        DateTimeOffset? reset = null;
        if (w.TryGetProperty("resets_at", out var s) && s.ValueKind == JsonValueKind.String &&
            DateTimeOffset.TryParse(s.GetString(), CultureInfo.InvariantCulture, DateTimeStyles.AssumeUniversal, out var d)) reset = d;
        return new LimitWindow(u.GetDouble(), reset);
    }
}

using System.Text.Json;

namespace Pillar.Core.Palette;

/// <summary>A user-defined palette command that opens a URL, file or folder. Shell execution is intentionally unsupported.</summary>
public sealed record CustomCommand(string Title, string Target, string[]? Keywords = null)
{
    public static readonly IReadOnlySet<string> AllowedSchemes = new HashSet<string> { "http", "https", "mailto", "file" };

    /// <summary>The URL or absolute path to open, or null when the target is unsafe or malformed.</summary>
    public Uri? ResolvedUri
    {
        get
        {
            if (Path.IsPathFullyQualified(Target) && !Target.Contains("://")) return new Uri(Path.GetFullPath(Target));
            return Uri.TryCreate(Target, UriKind.Absolute, out var u) && AllowedSchemes.Contains(u.Scheme.ToLowerInvariant()) ? u : null;
        }
    }

    /// <summary>Decodes a JSON array (keys: title, target, keywords), silently dropping invalid entries.</summary>
    public static IReadOnlyList<CustomCommand> Parse(string json)
    {
        try
        {
            var all = JsonSerializer.Deserialize<List<CustomCommand>>(json, new JsonSerializerOptions { PropertyNameCaseInsensitive = true });
            return all?.Where(c => !string.IsNullOrWhiteSpace(c.Title) && c.Target is not null && c.ResolvedUri is not null).ToList() ?? new();
        }
        catch (JsonException) { return Array.Empty<CustomCommand>(); }
    }
}

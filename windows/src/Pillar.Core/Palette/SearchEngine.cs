namespace Pillar.Core.Palette;

public sealed record SearchEngine(string Name, string Keyword, string Template)
{
    /// <summary>The search URL for a query, or null when the template is not http(s) or lacks the %s placeholder.</summary>
    public Uri? UrlFor(string query)
    {
        if (!Template.Contains("%s", StringComparison.Ordinal)) return null;
        if (!Uri.TryCreate(Template.Replace("%s", "x"), UriKind.Absolute, out var probe) || probe.Scheme is not ("http" or "https")) return null;
        return Uri.TryCreate(Template.Replace("%s", Uri.EscapeDataString(query)), UriKind.Absolute, out var url) ? url : null;
    }

    public static readonly IReadOnlyList<SearchEngine> Defaults = new[]
    {
        new SearchEngine("Google", "g", "https://www.google.com/search?q=%s"),
        new SearchEngine("DuckDuckGo", "ddg", "https://duckduckgo.com/?q=%s"),
        new SearchEngine("Wikipedia", "w", "https://en.wikipedia.org/w/index.php?search=%s"),
        new SearchEngine("GitHub", "gh", "https://github.com/search?q=%s"),
        new SearchEngine("YouTube", "yt", "https://www.youtube.com/results?search_query=%s"),
        new SearchEngine("Microsoft Learn", "ms", "https://learn.microsoft.com/search/?terms=%s"),
    };

    /// <summary>Splits "g swift concurrency" into (engine, "swift concurrency").</summary>
    public static (SearchEngine Engine, string Query)? Parse(string input, IEnumerable<SearchEngine> engines)
    {
        var parts = input.Trim().Split(' ', 2, StringSplitOptions.RemoveEmptyEntries);
        if (parts.Length != 2) return null;
        var engine = engines.FirstOrDefault(e => string.Equals(e.Keyword, parts[0], StringComparison.OrdinalIgnoreCase));
        var q = parts[1].Trim();
        return engine is null || q.Length == 0 ? null : (engine, q);
    }
}

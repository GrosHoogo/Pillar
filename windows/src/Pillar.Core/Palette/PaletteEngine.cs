namespace Pillar.Core.Palette;

public sealed record PaletteResult(string Id, string Title, string? Subtitle, string Glyph, int Score, Action Run);

/// <summary>A source of palette results (commands, apps, clipboard, calculator, ...).</summary>
public interface IPaletteProvider
{
    IEnumerable<PaletteResult> Results(string query);
}

public sealed record PaletteCommand(string Id, string Title, string Glyph, Action Run, string? Subtitle = null, string[]? Keywords = null);

public sealed class CommandsProvider : IPaletteProvider
{
    public List<PaletteCommand> Commands { get; } = new();

    public IEnumerable<PaletteResult> Results(string query)
    {
        foreach (var c in Commands)
        {
            var best = new[] { c.Title }.Concat(c.Keywords ?? Array.Empty<string>())
                .Select(s => FuzzyMatcher.Score(query, s)).Where(s => s is not null).Select(s => s!.Value).DefaultIfEmpty(int.MinValue).Max();
            if (best != int.MinValue) yield return new PaletteResult(c.Id, c.Title, c.Subtitle, c.Glyph, best + 5, c.Run);
        }
    }
}

public sealed class CalculatorProvider : IPaletteProvider
{
    private readonly Action<string> _copy;
    public CalculatorProvider(Action<string> copy) => _copy = copy;

    public IEnumerable<PaletteResult> Results(string query)
    {
        if (!Calculator.LooksLikeExpression(query) || Calculator.Evaluate(query) is not { } value) yield break;
        var text = Calculator.Format(value);
        yield return new PaletteResult("calc", "= " + text, "Press Enter to copy the result", "", 10_000, () => _copy(text));
    }
}

public sealed class WebSearchProvider : IPaletteProvider
{
    private readonly Action<Uri> _open;
    public List<SearchEngine> Engines { get; }
    public WebSearchProvider(Action<Uri> open, IEnumerable<SearchEngine>? engines = null)
    {
        _open = open;
        Engines = (engines ?? SearchEngine.Defaults).ToList();
    }

    public IEnumerable<PaletteResult> Results(string query)
    {
        if (SearchEngine.Parse(query, Engines) is not { } hit || hit.Engine.UrlFor(hit.Query) is not { } url) yield break;
        yield return new PaletteResult("search." + hit.Engine.Keyword, $"Search {hit.Engine.Name} for “{hit.Query}”", url.Host, "", 9_000, () => _open(url));
    }
}

/// <summary>Merges provider results, best first; the first result for an id wins.</summary>
public sealed class PaletteEngine
{
    public List<IPaletteProvider> Providers { get; } = new();

    public IReadOnlyList<PaletteResult> Search(string query, int limit = 30)
    {
        var q = query.Trim();
        var seen = new HashSet<string>();
        return Providers.SelectMany(p => p.Results(q)).OrderByDescending(r => r.Score).Where(r => seen.Add(r.Id)).Take(limit).ToList();
    }
}

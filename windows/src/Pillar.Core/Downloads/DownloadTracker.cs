namespace Pillar.Core.Downloads;

public enum DownloadEventKind { Started, Completed, Cancelled }
public readonly record struct DownloadEvent(DownloadEventKind Kind, string Name);

/// <summary>
/// Detects browser downloads from directory listings only. Browsers do not publish total sizes, so Pillar reports start and
/// completion, never a percentage. Detection relies on partial-file suffixes (Chrome/Edge/Brave, Firefox, Opera).
/// </summary>
public sealed class DownloadTracker
{
    public static readonly string[] PartialSuffixes = { "crdownload", "download", "part", "partial", "opdownload" };
    private HashSet<string> _active = new();

    public static string? BaseNameOfPartial(string file)
    {
        var ext = Path.GetExtension(file).TrimStart('.').ToLowerInvariant();
        if (!PartialSuffixes.Contains(ext)) return null;
        var baseName = Path.GetFileNameWithoutExtension(file);
        return baseName.Length == 0 || baseName.StartsWith('.') ? null : baseName;
    }

    public IReadOnlySet<string> ActiveDownloads => _active;

    public IReadOnlyList<DownloadEvent> Ingest(IReadOnlySet<string> names)
    {
        var partials = names.Select(BaseNameOfPartial).Where(b => b is not null).Select(b => b!).ToHashSet();
        var events = new List<DownloadEvent>();
        foreach (var b in partials.Except(_active).OrderBy(x => x, StringComparer.Ordinal)) events.Add(new(DownloadEventKind.Started, b));
        foreach (var b in _active.Except(partials).OrderBy(x => x, StringComparer.Ordinal))
            events.Add(new(names.Contains(b) ? DownloadEventKind.Completed : DownloadEventKind.Cancelled, b));
        _active = partials;
        return events;
    }
}

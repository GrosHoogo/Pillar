using System.Text.RegularExpressions;

namespace Pillar.Core.Clipboard;

public enum ClipboardKind { Text, Url, Email, Color, Image, File }

public sealed record ClipboardItem
{
    public Guid Id { get; init; } = Guid.NewGuid();
    public ClipboardKind Kind { get; init; }
    /// <summary>Text, URL, color string or file path. For images, a short description.</summary>
    public required string Text { get; init; }
    /// <summary>PNG bytes for images (kept small by the caller).</summary>
    public byte[]? ImageData { get; init; }
    public string? SourceApp { get; init; }
    public DateTimeOffset CopiedAt { get; init; } = DateTimeOffset.UtcNow;
    public bool IsPinned { get; init; }
    public bool IsFavorite { get; init; }
    /// <summary>Text found in an image by on-device OCR (searchable); null when none was found.</summary>
    public string? RecognizedText { get; init; }
}

/// <summary>Classifies copied text so the UI can offer smart actions.</summary>
public static partial class ClipboardClassifier
{
    [GeneratedRegex(@"^[A-Z0-9a-z._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}$")] private static partial Regex EmailRx();
    [GeneratedRegex(@"^#(?:[0-9a-fA-F]{3}|[0-9a-fA-F]{6}|[0-9a-fA-F]{8})$")] private static partial Regex HexRx();
    [GeneratedRegex(@"^(?:rgb|hsl)a?\(\s*[\d.%\s,/]+\)$")] private static partial Regex FuncRx();

    public static ClipboardKind KindOf(string raw)
    {
        var s = raw.Trim();
        if (s.Length == 0 || s.Contains('\n')) return ClipboardKind.Text;
        if (Uri.TryCreate(s, UriKind.Absolute, out var url) && (url.Scheme == "http" || url.Scheme == "https")
            && (url.Host.Contains('.') || url.Host == "localhost")) return ClipboardKind.Url;
        if (EmailRx().IsMatch(s)) return ClipboardKind.Email;
        if (HexRx().IsMatch(s) || FuncRx().IsMatch(s)) return ClipboardKind.Color;
        return ClipboardKind.Text;
    }
}

/// <summary>In-memory clipboard history with pinning, favorites, search, limits and persistence hooks.</summary>
public sealed class ClipboardStore
{
    private readonly List<ClipboardItem> _items;
    private int _limit;

    public ClipboardStore(IEnumerable<ClipboardItem>? items = null, int limit = 200)
    {
        _items = items?.ToList() ?? new List<ClipboardItem>();
        _limit = Math.Max(limit, 1);
    }

    public IReadOnlyList<ClipboardItem> Items => _items;
    public event Action<IReadOnlyList<ClipboardItem>>? Changed;

    public int Limit { get => _limit; set { _limit = Math.Max(value, 1); Trim(); } }

    /// <summary>Adds an item on top. A duplicate (same kind and content) moves to the top, keeping its flags.</summary>
    public ClipboardItem Add(ClipboardItem item)
    {
        var i = _items.FindIndex(x => x.Kind == item.Kind && x.Text == item.Text
            && ((x.ImageData is null && item.ImageData is null) || (x.ImageData is not null && item.ImageData is not null && x.ImageData.AsSpan().SequenceEqual(item.ImageData))));
        if (i >= 0)
        {
            var old = _items[i];
            _items.RemoveAt(i);
            item = item with { IsPinned = old.IsPinned, IsFavorite = old.IsFavorite };
        }
        _items.Insert(0, item);
        Trim();
        Changed?.Invoke(_items);
        return item;
    }

    public void Remove(Guid id) { _items.RemoveAll(x => x.Id == id); Changed?.Invoke(_items); }
    public void SetRecognizedText(Guid id, string? text) => Mutate(id, x => x with { RecognizedText = text });
    public void TogglePinned(Guid id) => Mutate(id, x => x with { IsPinned = !x.IsPinned });
    public void ToggleFavorite(Guid id) => Mutate(id, x => x with { IsFavorite = !x.IsFavorite });

    /// <summary>Removes everything except pinned items (unless <paramref name="includingPinned"/>).</summary>
    public void Clear(bool includingPinned = false)
    {
        _items.RemoveAll(x => includingPinned || !x.IsPinned);
        Changed?.Invoke(_items);
    }

    /// <summary>Pinned first, then most recent. Optional kind filter and case-insensitive substring search.</summary>
    public IReadOnlyList<ClipboardItem> Results(string query = "", ClipboardKind? kind = null, bool favoritesOnly = false)
    {
        var q = query.Trim();
        bool Has(string? s) => s?.Contains(q, StringComparison.CurrentCultureIgnoreCase) == true;
        return _items
            .Where(x => (kind is null || x.Kind == kind) && (!favoritesOnly || x.IsFavorite)
                        && (q.Length == 0 || Has(x.Text) || Has(x.SourceApp) || Has(x.RecognizedText)))
            .OrderByDescending(x => x.IsPinned).ThenByDescending(x => x.CopiedAt).ToList();
    }

    private void Mutate(Guid id, Func<ClipboardItem, ClipboardItem> f)
    {
        var i = _items.FindIndex(x => x.Id == id);
        if (i < 0) return;
        _items[i] = f(_items[i]);
        Changed?.Invoke(_items);
    }

    /// <summary>Drops the oldest unpinned, non-favorite items beyond the limit.</summary>
    private void Trim()
    {
        var overflow = _items.Count - _limit;
        for (var i = _items.Count - 1; i >= 0 && overflow > 0; i--)
            if (!_items[i].IsPinned && !_items[i].IsFavorite) { _items.RemoveAt(i); overflow--; }
    }
}

/// <summary>Decides whether a copy should be recorded at all.</summary>
public sealed record ClipboardPrivacyPolicy
{
    /// <summary>Clipboard formats that password managers and Windows use to mark sensitive or transient content.</summary>
    public static readonly IReadOnlySet<string> SensitiveFormats = new HashSet<string>(StringComparer.OrdinalIgnoreCase)
    {
        "ExcludeClipboardContentFromMonitorProcessing", // Windows clipboard history / cloud sync opt-out
        "CanIncludeInClipboardHistory",                 // 0 = must not be recorded
        "CanUploadToCloudClipboard",
        "Clipboard Viewer Ignore",                      // legacy marker used by password managers
    };

    /// <summary>Executable names (without extension) whose copies are never recorded.</summary>
    public static readonly IReadOnlySet<string> DefaultExcludedProcesses = new HashSet<string>(StringComparer.OrdinalIgnoreCase)
    {
        "1Password", "Bitwarden", "KeePass", "KeePassXC", "LastPass", "Dashlane", "Enpass", "NordPass", "RoboForm",
    };

    public IReadOnlySet<string> ExcludedProcesses { get; init; } = DefaultExcludedProcesses;

    public bool ShouldRecord(string? foregroundProcess, IEnumerable<string> clipboardFormats)
    {
        if (foregroundProcess is not null && ExcludedProcesses.Contains(ProcessName(foregroundProcess))) return false;
        return !clipboardFormats.Any(f => SensitiveFormats.Contains(f));
    }

    /// <summary>Executable name without folder or extension; accepts both Windows and POSIX separators.</summary>
    private static string ProcessName(string path)
    {
        var name = path[(path.LastIndexOfAny(new[] { '\\', '/' }) + 1)..];
        var dot = name.LastIndexOf('.');
        return dot > 0 ? name[..dot] : name;
    }
}

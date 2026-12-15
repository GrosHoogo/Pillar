using System.IO;
using System.Windows.Threading;
using Pillar.App.Native;
using Pillar.Core.Downloads;

namespace Pillar.App.Services;

/// <summary>
/// Watches the Downloads folder with a file-system watcher (no polling) and reports when a browser download starts and ends.
/// Browsers do not publish totals, so there is never a percentage.
/// </summary>
public sealed class DownloadsWatcher : IDisposable
{
    private readonly DownloadTracker _tracker = new();
    private readonly DispatcherTimer _debounce = new() { Interval = TimeSpan.FromMilliseconds(400) };
    private FileSystemWatcher? _watcher;
    private string _folder = "";

    public event Action<DownloadEvent>? Event;

    public void Start()
    {
        if (_watcher is not null) return;
        _folder = Win32Extras.DownloadsFolder();
        if (!Directory.Exists(_folder)) return;
        try
        {
            _watcher = new FileSystemWatcher(_folder) { NotifyFilter = NotifyFilters.FileName | NotifyFilters.LastWrite, EnableRaisingEvents = true };
        }
        catch (Exception e) when (e is ArgumentException or IOException or UnauthorizedAccessException) { return; }
        void Kick(object? s, EventArgs e) => System.Windows.Application.Current?.Dispatcher.BeginInvoke(new Action(() => { _debounce.Stop(); _debounce.Start(); }));
        _watcher.Created += (s, e) => Kick(s, e);
        _watcher.Renamed += (s, e) => Kick(s, e);
        _watcher.Deleted += (s, e) => Kick(s, e);
        _debounce.Tick += (_, _) => { _debounce.Stop(); Scan(announce: true); };
        Scan(announce: false);   // baseline: files that were already downloading are not announced
    }

    private void Scan(bool announce)
    {
        HashSet<string> names;
        try { names = Directory.EnumerateFileSystemEntries(_folder).Select(Path.GetFileName).Where(n => n is not null).Select(n => n!).ToHashSet(); }
        catch (Exception e) when (e is IOException or UnauthorizedAccessException) { return; }
        foreach (var ev in _tracker.Ingest(names)) if (announce) Event?.Invoke(ev);
    }

    public void Stop()
    {
        _debounce.Stop();
        _watcher?.Dispose();
        _watcher = null;
    }

    public void Dispose() => Stop();
}

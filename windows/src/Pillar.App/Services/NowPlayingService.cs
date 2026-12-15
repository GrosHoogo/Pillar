using System.IO;
using Windows.Media.Control;

namespace Pillar.App.Services;

public sealed record TrackInfo(string Title, string Artist, string Album, bool IsPlaying, double PositionSeconds,
    double DurationSeconds, DateTimeOffset PositionAt, byte[]? Artwork, string? SourceApp);

/// <summary>
/// System-wide Now Playing through Windows' public media session API (GSMTC): works with Spotify, Apple Music,
/// browsers, VLC and anything else that publishes to the system media controls. No permission prompt is needed.
/// </summary>
public sealed class NowPlayingService : IDisposable
{
    private GlobalSystemMediaTransportControlsSessionManager? _manager;
    private GlobalSystemMediaTransportControlsSession? _session;
    private int _generation;

    /// <summary>Raised on a background thread; the view model marshals to the UI thread.</summary>
    public event Action<TrackInfo?>? Changed;
    public string? LastError { get; private set; }

    public async Task StartAsync()
    {
        try
        {
            _manager = await GlobalSystemMediaTransportControlsSessionManager.RequestAsync();
            _manager.CurrentSessionChanged += (_, _) => Attach();
            Attach();
        }
        catch (Exception e) { LastError = e.Message; }
    }

    private void Attach()
    {
        if (_session is not null)
        {
            _session.MediaPropertiesChanged -= OnChanged;
            _session.PlaybackInfoChanged -= OnChanged;
            _session.TimelinePropertiesChanged -= OnChanged;
        }
        _session = _manager?.GetCurrentSession();
        if (_session is not null)
        {
            _session.MediaPropertiesChanged += OnChanged;
            _session.PlaybackInfoChanged += OnChanged;
            _session.TimelinePropertiesChanged += OnChanged;
        }
        _ = RefreshAsync();
    }

    private void OnChanged(GlobalSystemMediaTransportControlsSession s, object _) => _ = RefreshAsync();

    private async Task RefreshAsync()
    {
        var generation = Interlocked.Increment(ref _generation);
        try
        {
            var session = _session;
            if (session is null) { Changed?.Invoke(null); return; }
            var props = await session.TryGetMediaPropertiesAsync();
            var playback = session.GetPlaybackInfo();
            var timeline = session.GetTimelineProperties();
            byte[]? art = null;
            if (props.Thumbnail is { } thumb)
            {
                using var stream = await thumb.OpenReadAsync();
                using var net = stream.AsStreamForRead();
                using var ms = new MemoryStream();
                await net.CopyToAsync(ms);
                art = ms.ToArray();
            }
            if (generation != _generation) return;          // a newer refresh superseded this one
            if (string.IsNullOrWhiteSpace(props.Title)) { Changed?.Invoke(null); return; }
            var playing = playback.PlaybackStatus == GlobalSystemMediaTransportControlsSessionPlaybackStatus.Playing;
            var end = (timeline.EndTime - timeline.StartTime).TotalSeconds;
            Changed?.Invoke(new TrackInfo(props.Title, props.Artist ?? "", props.AlbumTitle ?? "", playing,
                (timeline.Position - timeline.StartTime).TotalSeconds, end > 0 ? end : 0,
                timeline.LastUpdatedTime, art, session.SourceAppUserModelId));
        }
        catch (Exception e) { LastError = e.Message; }
    }

    public Task PlayPauseAsync() => Run(s => s.TryTogglePlayPauseAsync().AsTask());
    public Task NextAsync() => Run(s => s.TrySkipNextAsync().AsTask());
    public Task PreviousAsync() => Run(s => s.TrySkipPreviousAsync().AsTask());
    public Task SeekAsync(double seconds) => Run(s => s.TryChangePlaybackPositionAsync((long)(seconds * TimeSpan.TicksPerSecond)).AsTask());

    private async Task Run(Func<GlobalSystemMediaTransportControlsSession, Task> action)
    {
        try { if (_session is { } s) await action(s); }
        catch (Exception e) { LastError = e.Message; }
    }

    public void Dispose() { _session = null; _manager = null; }
}

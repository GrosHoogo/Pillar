using System.Collections.ObjectModel;
using System.IO;
using System.Media;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using System.Windows.Threading;
using Pillar.App.Services;
using Pillar.Core.Activities;
using Pillar.Core.Clipboard;
using Pillar.Core.Island;
using Pillar.Core.Battery;
using Pillar.Core.Downloads;
using Pillar.Core.NowPlaying;
using Pillar.Core.Persistence;
using Pillar.Core.Settings;
using Pillar.Core.Timers;

namespace Pillar.App.ViewModels;

public enum IslandTab { Home, Music, Clipboard, Settings }

public sealed record LyricSlot(string Text, int Distance)
{
    public bool IsCurrent => Distance == 0;
    public double Opacity => Distance == 0 ? 1 : Math.Max(0.12, 0.55 - 0.15 * (Math.Abs(Distance) - 1));
}

public sealed record ThemeOption(IslandTheme Theme, string Name, System.Windows.Media.Brush Swatch);
public sealed record TimerRow(string Id, string Label, string Remaining, bool IsPaused);
public sealed record ClipboardRow(ClipboardItem Item, string Glyph, string Preview, string Number)
{
    public bool IsPinned => Item.IsPinned;
}

/// <summary>Everything the island shows. Lives on the UI thread; background services marshal into it.</summary>
public sealed partial class IslandViewModel : ObservableObject, IDisposable
{
    private static readonly Dictionary<IslandTheme, (string Top, string Bottom, string Accent)> Palettes = new()
    {
        [IslandTheme.Midnight] = ("#0D0D12", "#181822", "#8B8FFF"),
        [IslandTheme.Graphite] = ("#101010", "#1F1F22", "#C8C8D0"),
        [IslandTheme.Ocean] = ("#08141F", "#0F2A40", "#4CC2FF"),
        [IslandTheme.Forest] = ("#0A1712", "#12301F", "#5BD68A"),
        [IslandTheme.Sunset] = ("#1D0F0C", "#3A1A14", "#FF8A5B"),
        [IslandTheme.Violet] = ("#150D26", "#2A1750", "#B58CFF"),
    };

    private readonly JsonFileStore<PillarSettings> _settingsStore = new("settings.json");
    private readonly JsonFileStore<List<ClipboardItem>> _clipboardFile = new("clipboard.json");
    private readonly LyricsService _lyricsService = new();
    private readonly ClipboardMonitor _clipboardMonitor;
    private readonly SystemStats _stats = new();
    private readonly DispatcherTimer _timerTick = new() { Interval = TimeSpan.FromSeconds(1) };
    private readonly DispatcherTimer _uiTick = new() { Interval = TimeSpan.FromSeconds(1) };
    private readonly DispatcherTimer _collapseTimer = new();
    private readonly DispatcherTimer _noticeTimer = new();
    private readonly DispatcherTimer _bannerTimer = new() { Interval = TimeSpan.FromSeconds(5) };
    private readonly HashSet<string> _timerActivityIds = new();
    private CancellationTokenSource? _lyricsCts;
    private IReadOnlyList<LyricLine> _lyrics = Array.Empty<LyricLine>();
    private string _trackKey = "";
    private bool _wasPlaying;
    private IslandTab _tab = IslandTab.Home;
    private PillarSettings _settings;
    private readonly BatteryService _battery = new();
    private readonly DownloadsWatcher _downloads = new();
    private bool _nowPlayingOn = true;

    public IslandViewModel()
    {
        _settings = _settingsStore.Load() ?? new PillarSettings();
        Machine = new IslandStateMachine(_settings.HoverToOpen);
        Activities = new ActivityManager();
        Timers = new TimerEngine(history: new JsonFileStore<List<TimerSession>>("timer-history.json").Load());
        Clipboard = new ClipboardStore(_clipboardFile.Load());
        _clipboardMonitor = new ClipboardMonitor(Clipboard);
        NowPlaying = new NowPlayingService();

        Themes = Enum.GetValues<IslandTheme>().Select(t => new ThemeOption(t, t.ToString(), Brush(Palettes[t].Accent))).ToList();
        Loc.Instance.Apply(_settings.Language);
        Weather = new WeatherViewModel(() => _settings.Fahrenheit) { SetEnabled = on => ApplySettings(x => x with { WeatherEnabled = on }) };
        Calendar = new CalendarViewModel();
        Claude = new ClaudeViewModel(() => _settings.ClaudeLiveLimits) { SetLiveEnabled = on => ApplySettings(x => x with { ClaudeLiveLimits = on }) };
        Modules = new ObservableCollection<ModuleRow>
        {
            new("nowplaying", "\uE8D6", "mNowPlaying", "mNowPlayingHint", this),
            new("battery", "\uE83F", "mBattery", "mBatteryHint", this),
            new("timers", "\uE916", "mTimers", "mTimersHint", this),
            new("downloads", "\uE896", "mDownloads", "mDownloadsHint", this),
            new("clipboard", "\uE77F", "mClipboard", "mClipboardHint", this),
        };
        _battery.Event += OnBatteryEvent;
        _downloads.Event += OnDownloadEvent;

        Activities.Changed += OnActivitiesChanged;
        Activities.RegisterActionHandler("timer.", OnTimerAction);
        Activities.RegisterActionHandler("music.", OnMusicAction);
        Timers.Ticked += OnTimersChanged;
        Timers.Finished += OnTimerFinished;
        Timers.HistoryChanged += h => new JsonFileStore<List<TimerSession>>("timer-history.json").Save(h.ToList());
        Clipboard.Changed += OnClipboardChanged;
        NowPlaying.Changed += t => System.Windows.Application.Current.Dispatcher.BeginInvoke(() => OnTrack(t));

        _timerTick.Tick += (_, _) => Timers.Tick();
        _uiTick.Tick += (_, _) => OnUiTick();
        _collapseTimer.Tick += (_, _) => { _collapseTimer.Stop(); Send(IslandEvent.Hover(false)); };
        _noticeTimer.Tick += (_, _) => { _noticeTimer.Stop(); Send(IslandEvent.NotificationDismissed); };
        _bannerTimer.Tick += (_, _) => { _bannerTimer.Stop(); Send(IslandEvent.MediaDismissed); };

        ApplyTheme();
        RefreshClipboardRows();
        if (_settings.ClipboardHistory) _clipboardMonitor.Start();
        ApplyModules();
    }

    // ------------------------------------------------------------------ core objects
    public IslandStateMachine Machine { get; }
    public ActivityManager Activities { get; }
    public TimerEngine Timers { get; }
    public ClipboardStore Clipboard { get; }
    public NowPlayingService NowPlaying { get; }
    public PillarSettings Settings => _settings;
    public IReadOnlyList<ThemeOption> Themes { get; }
    public WeatherViewModel Weather { get; }
    public CalendarViewModel Calendar { get; }
    public ClaudeViewModel Claude { get; }
    public ObservableCollection<ModuleRow> Modules { get; }

    /// <summary>Raised when the island should animate to a new mode.</summary>
    public event Action<IslandMode>? ModeChanged;

    public async Task StartAsync()
    {
        if (_nowPlayingOn) await NowPlaying.StartAsync();
        if (_settings.WeatherEnabled) _ = Weather.RefreshAsync();
        if (!_settings.OnboardingCompleted) StartOnboarding();
    }

    // ------------------------------------------------------------------ mode / hover
    public IslandMode Mode => Machine.State.Destination;
    public bool IsExpanded => Mode == IslandMode.Expanded;
    public bool IsMediaMode => Mode == IslandMode.Media;
    public bool IsNoticeMode => Mode == IslandMode.Notification;
    public bool IsCompactLayer => Mode is IslandMode.Idle or IslandMode.Compact or IslandMode.MultiActivity;
    public double Scale => _settings.Scale;
    public double HorizontalOffset => _settings.HorizontalOffset;

    public void Send(IslandEvent e)
    {
        var before = Machine.State.Destination;
        Machine.Send(e);
        if (Machine.State.Destination == before) return;
        Raise(nameof(Mode)); Raise(nameof(IsExpanded)); Raise(nameof(IsMediaMode));
        Raise(nameof(IsNoticeMode)); Raise(nameof(IsCompactLayer));
        UpdateTickers();
        if (IsExpanded) OnDashboardShown();
        ModeChanged?.Invoke(Mode);
    }

    public void FinishTransition() => Machine.Send(IslandEvent.TransitionFinished);

    public void HoverEnter() { _collapseTimer.Stop(); Send(IslandEvent.Hover(true)); }

    public void HoverLeave()
    {
        _collapseTimer.Interval = TimeSpan.FromSeconds(Math.Clamp(_settings.CollapseDelay, 0.05, 3));
        _collapseTimer.Stop();
        _collapseTimer.Start();
    }

    public void Collapse() => Send(IslandEvent.Collapse);

    // ------------------------------------------------------------------ tabs
    public IslandTab Tab
    {
        get => _tab;
        set
        {
            if (!Set(ref _tab, value)) return;
            Raise(nameof(IsHomeTab)); Raise(nameof(IsMusicTab)); Raise(nameof(IsClipboardTab)); Raise(nameof(IsSettingsTab));
            UpdateTickers();
            if (IsExpanded) OnDashboardShown();
        }
    }
    public bool IsHomeTab => Tab == IslandTab.Home;
    public bool IsMusicTab => Tab == IslandTab.Music;
    public bool IsClipboardTab => Tab == IslandTab.Clipboard;
    public bool IsSettingsTab => Tab == IslandTab.Settings;
    public System.Windows.Input.ICommand SelectTab => new RelayCommand(p => Tab = Enum.Parse<IslandTab>((string)p!));

    // ------------------------------------------------------------------ theme
    private System.Windows.Media.Brush _background = System.Windows.Media.Brushes.Black;
    private System.Windows.Media.Brush _accent = System.Windows.Media.Brushes.White;
    public System.Windows.Media.Brush BackgroundBrush { get => _background; private set => Set(ref _background, value); }
    public System.Windows.Media.Brush AccentBrush { get => _accent; private set => Set(ref _accent, value); }

    private static System.Windows.Media.Brush Brush(string hex)
    {
        var b = new SolidColorBrush((System.Windows.Media.Color)ColorConverter.ConvertFromString(hex));
        b.Freeze();
        return b;
    }

    private void ApplyTheme()
    {
        var (top, bottom, accent) = Palettes[_settings.Theme];
        var gradient = new LinearGradientBrush((System.Windows.Media.Color)ColorConverter.ConvertFromString(top),
            (System.Windows.Media.Color)ColorConverter.ConvertFromString(bottom), 90);
        gradient.Freeze();
        BackgroundBrush = gradient;
        AccentBrush = Brush(accent);
    }

    // ------------------------------------------------------------------ settings
    public void ApplySettings(Func<PillarSettings, PillarSettings> change)
    {
        var old = _settings;
        _settings = change(old);
        try { _settingsStore.Save(_settings); } catch (IOException) { }
        Machine.HoverExpands = _settings.HoverToOpen;
        if (_settings.Theme != old.Theme) ApplyTheme();
        if (_settings.ClipboardHistory != old.ClipboardHistory)
        {
            if (_settings.ClipboardHistory) _clipboardMonitor.Start(); else _clipboardMonitor.Stop();
            Raise(nameof(ClipboardEnabled));
        }
        if (_settings.LaunchAtLogin != old.LaunchAtLogin) StartupRegistration.Apply(_settings.LaunchAtLogin);
        if (_settings.ShowLyrics != old.ShowLyrics && _settings.ShowLyrics) _ = LoadLyricsAsync();
        if (_settings.ShowLyrics != old.ShowLyrics && !_settings.ShowLyrics) { _lyrics = Array.Empty<LyricLine>(); RefreshLyrics(); }
        Raise(nameof(Settings)); Raise(nameof(HoverToOpen)); Raise(nameof(LaunchAtLogin));
        Raise(nameof(ClipboardHistory)); Raise(nameof(ShowLyrics)); Raise(nameof(ScaleText)); Raise(nameof(CollapseDelayText));
        Raise(nameof(Scale)); Raise(nameof(HorizontalOffset)); Raise(nameof(LyricsHint));
        OnSettingsChanged(old);
        if (Math.Abs(old.Scale - _settings.Scale) > 1e-6 || Math.Abs(old.HorizontalOffset - _settings.HorizontalOffset) > 1e-6 || old.Style != _settings.Style)
            ModeChanged?.Invoke(Mode);
    }

    public bool HoverToOpen { get => _settings.HoverToOpen; set => ApplySettings(s => s with { HoverToOpen = value }); }
    public bool LaunchAtLogin { get => _settings.LaunchAtLogin; set => ApplySettings(s => s with { LaunchAtLogin = value }); }
    public bool ClipboardHistory { get => _settings.ClipboardHistory; set => ApplySettings(s => s with { ClipboardHistory = value }); }
    public bool ShowLyrics { get => _settings.ShowLyrics; set => ApplySettings(s => s with { ShowLyrics = value }); }
    public string ScaleText => $"{_settings.Scale * 100:0}%";
    public string CollapseDelayText => $"{_settings.CollapseDelay:0.0} s";
    public System.Windows.Input.ICommand ScaleUp => new RelayCommand(() => ApplySettings(s => s with { Scale = Math.Round(Math.Min(s.Scale + 0.1, 1.5), 1) }));
    public System.Windows.Input.ICommand ScaleDown => new RelayCommand(() => ApplySettings(s => s with { Scale = Math.Round(Math.Max(s.Scale - 0.1, 0.7), 1) }));
    public System.Windows.Input.ICommand DelayUp => new RelayCommand(() => ApplySettings(s => s with { CollapseDelay = Math.Round(Math.Min(s.CollapseDelay + 0.1, 2), 1) }));
    public System.Windows.Input.ICommand DelayDown => new RelayCommand(() => ApplySettings(s => s with { CollapseDelay = Math.Round(Math.Max(s.CollapseDelay - 0.1, 0.1), 1) }));
    public System.Windows.Input.ICommand SelectTheme => new RelayCommand(p => ApplySettings(s => s with { Theme = (IslandTheme)p! }));
    public System.Windows.Input.ICommand ResetSettings => new RelayCommand(() => ApplySettings(_ => new PillarSettings { OnboardingCompleted = true, ModuleOverrides = new() }));

    // ------------------------------------------------------------------ activities and notices
    public ObservableCollection<Activity> ActivityList { get; } = new();
    public Activity? TopActivity => Activities.Top;
    public bool CompactHasTitle => TopActivity is not null;
    public string CompactTitle => TopActivity?.Title ?? "";
    public string CompactSubtitle => Activities.Count > 1 ? $"+{Activities.Count - 1}" : TopActivity?.Subtitle ?? "";
    public string CompactGlyph => TopActivity?.Glyph ?? "";
    public double CompactProgress => TopActivity?.Progress ?? 0;
    public bool CompactHasProgress => TopActivity?.Progress is not null;

    private void OnActivitiesChanged()
    {
        ActivityList.Clear();
        foreach (var a in Activities.Activities) ActivityList.Add(a);
        Raise(nameof(TopActivity)); Raise(nameof(CompactHasTitle)); Raise(nameof(CompactTitle)); Raise(nameof(CompactSubtitle));
        Raise(nameof(CompactGlyph)); Raise(nameof(CompactProgress)); Raise(nameof(CompactHasProgress));
        Send(IslandEvent.ActivityCount(Activities.Count));
    }

    private string _noticeTitle = "", _noticeSubtitle = "", _noticeGlyph = "";
    public string NoticeTitle { get => _noticeTitle; private set => Set(ref _noticeTitle, value); }
    public string NoticeSubtitle { get => _noticeSubtitle; private set => Set(ref _noticeSubtitle, value); }
    public string NoticeGlyph { get => _noticeGlyph; private set => Set(ref _noticeGlyph, value); }

    public void PostNotice(string title, string subtitle, string glyph, double seconds = 5)
    {
        NoticeTitle = title; NoticeSubtitle = subtitle; NoticeGlyph = glyph;
        _noticeTimer.Stop();
        _noticeTimer.Interval = TimeSpan.FromSeconds(seconds);
        _noticeTimer.Start();
        Send(IslandEvent.NotificationPosted);
    }

    // ------------------------------------------------------------------ timers
    public ObservableCollection<TimerRow> RunningTimers { get; } = new();
    public bool HasTimers => RunningTimers.Count > 0;

    public System.Windows.Input.ICommand StartTimer => new RelayCommand(p =>
        Timers.StartCountdown($"{p} {Loc.T("minTimer")}", TimeSpan.FromMinutes(double.Parse((string)p!, System.Globalization.CultureInfo.InvariantCulture))));
    public System.Windows.Input.ICommand StartFocus => new RelayCommand(() =>
        Timers.StartCountdown(Loc.T("focusLabel"), new PomodoroPlan().Focus, TimerKind.PomodoroFocus));
    public System.Windows.Input.ICommand TogglePauseTimer => new RelayCommand(p =>
    {
        var row = (TimerRow)p!;
        if (row.IsPaused) Timers.Resume(row.Id); else Timers.Pause(row.Id);
    });
    public System.Windows.Input.ICommand StopTimer => new RelayCommand(p => Timers.Stop(((TimerRow)p!).Id));

    private void OnTimersChanged()
    {
        var now = Timers.Now;
        RunningTimers.Clear();
        var live = new HashSet<string>();
        foreach (var t in Timers.Timers)
        {
            var remaining = t.Remaining(now) ?? t.Elapsed(now);
            var text = FormatClock(remaining.TotalSeconds);
            RunningTimers.Add(new TimerRow(t.Id, t.Label, text, t.IsPaused));
            var id = "timer." + t.Id;
            live.Add(id);
            Activities.Upsert(new Activity
            {
                Id = id, Title = t.Label, Subtitle = t.IsPaused ? $"{text} · {Loc.T("paused")}" : text, Glyph = "",
                Progress = t.Duration is { } d ? t.Elapsed(now).TotalSeconds / d.TotalSeconds : null,
                Actions = new[]
                {
                    new ActivityAction(t.IsPaused ? "resume" : "pause", t.IsPaused ? Loc.T("resume") : Loc.T("pause")),
                    new ActivityAction("stop", Loc.T("stop"), IsDestructive: true),
                },
            });
        }
        foreach (var gone in _timerActivityIds.Except(live).ToList()) Activities.End(gone);
        _timerActivityIds.Clear();
        foreach (var id in live) _timerActivityIds.Add(id);
        Raise(nameof(HasTimers));
        if (Timers.HasRunning) { if (!_timerTick.IsEnabled) _timerTick.Start(); } else _timerTick.Stop();
    }

    private void OnTimerAction(string activityId, string action)
    {
        var id = activityId["timer.".Length..];
        switch (action)
        {
            case "pause": Timers.Pause(id); break;
            case "resume": Timers.Resume(id); break;
            case "stop": Timers.Stop(id); break;
        }
    }

    private void OnTimerFinished(PillarTimer t)
    {
        SystemSounds.Asterisk.Play();
        PostNotice(t.Kind == TimerKind.PomodoroFocus ? Loc.T("focusDone") : Loc.T("timerDone"), t.Label, "", 8);
        if (t.Kind != TimerKind.PomodoroFocus) return;
        var plan = new PomodoroPlan();
        var today = DateTimeOffset.Now.Date;
        var done = Timers.History.Count(h => h.Completed && h.Kind == TimerKind.PomodoroFocus && h.StartedAt.ToLocalTime().Date == today);
        var next = plan.NextBreak(done);
        Timers.StartCountdown(Loc.T("breakLabel"), next.Duration, next.Kind);
    }

    // ------------------------------------------------------------------ music
    private TrackInfo? _track;
    private BitmapImage? _artwork;
    private double _progress;
    private string _positionText = "0:00", _durationText = "0:00", _lyricsStatus = "";
    private IReadOnlyList<LyricSlot> _lyricSlots = Array.Empty<LyricSlot>();

    public bool HasTrack => _track is not null;
    public string TrackTitle => _track?.Title ?? Loc.T("nothingPlaying");
    public string TrackArtist => _track?.Artist ?? "";
    public bool IsPlaying => _track?.IsPlaying == true;
    public string PlayPauseGlyph => IsPlaying ? "" : "";
    public BitmapImage? Artwork { get => _artwork; private set => Set(ref _artwork, value); }
    public double Progress { get => _progress; private set => Set(ref _progress, value); }
    public string PositionText { get => _positionText; private set => Set(ref _positionText, value); }
    public string DurationText { get => _durationText; private set => Set(ref _durationText, value); }
    public IReadOnlyList<LyricSlot> LyricSlots { get => _lyricSlots; private set => Set(ref _lyricSlots, value); }
    public string LyricsStatus { get => _lyricsStatus; private set => Set(ref _lyricsStatus, value); }
    public string LyricsHint => ShowLyrics ? LyricsStatus : Loc.T("showLyricsHint");

    public System.Windows.Input.ICommand PlayPause => new RelayCommand(() => _ = NowPlaying.PlayPauseAsync());
    public System.Windows.Input.ICommand NextTrack => new RelayCommand(() => _ = NowPlaying.NextAsync());
    public System.Windows.Input.ICommand PreviousTrack => new RelayCommand(() => _ = NowPlaying.PreviousAsync());
    public System.Windows.Input.ICommand EnableLyrics => new RelayCommand(() => ShowLyrics = true);

    public void SeekTo(double fraction)
    {
        if (_track is { DurationSeconds: > 0 } t) _ = NowPlaying.SeekAsync(Math.Clamp(fraction, 0, 1) * t.DurationSeconds);
    }

    private void OnTrack(TrackInfo? t)
    {
        if (!_nowPlayingOn) t = null;
        var key = t is null ? "" : $"{t.Title}\u0001{t.Artist}";
        var changed = key != _trackKey;
        var started = t?.IsPlaying == true && !_wasPlaying;
        _track = t;
        _trackKey = key;
        _wasPlaying = t?.IsPlaying == true;
        Artwork = t is null ? null : Decode(t.Artwork);
        Raise(nameof(HasTrack)); Raise(nameof(TrackTitle)); Raise(nameof(TrackArtist));
        Raise(nameof(IsPlaying)); Raise(nameof(PlayPauseGlyph));
        UpdateMusicActivity();
        Send(IslandEvent.MediaAvailability(t is not null));
        RefreshPosition();
        UpdateTickers();
        if (changed)
        {
            _lyrics = Array.Empty<LyricLine>();
            RefreshLyrics();
            if (t is not null && _settings.ShowLyrics) _ = LoadLyricsAsync();
        }
        if (t is not null && (changed || started) && t.IsPlaying && !IsExpanded)
        {
            _bannerTimer.Stop(); _bannerTimer.Start();
            Send(IslandEvent.MediaPosted);
        }
    }

    private void UpdateMusicActivity()
    {
        if (_track is { IsPlaying: true } t)
            Activities.Upsert(new Activity
            {
                Id = "music.now", Title = t.Title, Subtitle = t.Artist, Glyph = "", Priority = ActivityPriority.Low,
                Actions = new[] { new ActivityAction("previous", Loc.T("cmdPrevious")), new ActivityAction("playpause", Loc.T("cmdPlayPause")), new ActivityAction("next", Loc.T("cmdNext")) },
            });
        else Activities.End("music.now");
    }

    private void OnMusicAction(string activityId, string action)
    {
        switch (action)
        {
            case "previous": _ = NowPlaying.PreviousAsync(); break;
            case "next": _ = NowPlaying.NextAsync(); break;
            default: _ = NowPlaying.PlayPauseAsync(); break;
        }
    }

    private async Task LoadLyricsAsync()
    {
        _lyricsCts?.Cancel();
        if (_track is not { } t) return;
        var cts = _lyricsCts = new CancellationTokenSource();
        LyricsStatus = Loc.T("fetchingLyrics"); Raise(nameof(LyricsHint));
        var lines = await _lyricsService.FetchAsync(t.Artist, t.Title, t.Album, t.DurationSeconds, cts.Token);
        if (cts.IsCancellationRequested) return;
        _lyrics = lines ?? Array.Empty<LyricLine>();
        LyricsStatus = lines is null ? Loc.T("noLyrics") : "";
        Raise(nameof(LyricsHint));
        RefreshLyrics();
    }

    private void RefreshPosition()
    {
        if (_track is not { } t) { Progress = 0; PositionText = DurationText = "0:00"; RefreshLyrics(); return; }
        var position = t.PositionSeconds + (t.IsPlaying ? (DateTimeOffset.UtcNow - t.PositionAt).TotalSeconds : 0);
        if (t.DurationSeconds > 0) position = Math.Min(position, t.DurationSeconds);
        Progress = t.DurationSeconds > 0 ? Math.Clamp(position / t.DurationSeconds, 0, 1) : 0;
        PositionText = FormatClock(position);
        DurationText = FormatClock(t.DurationSeconds);
        RefreshLyrics(position);
    }

    private void RefreshLyrics(double? position = null)
    {
        if (_lyrics.Count == 0) { LyricSlots = Array.Empty<LyricSlot>(); return; }
        var pos = position ?? (_track is { } t ? t.PositionSeconds : 0);
        var current = LrcParser.CurrentIndex(_lyrics, pos) ?? -1;
        LyricSlots = Enumerable.Range(-3, 7)
            .Select(d => new LyricSlot(current + d >= 0 && current + d < _lyrics.Count ? _lyrics[current + d].Text : "", d))
            .ToList();
    }

    private static BitmapImage? Decode(byte[]? bytes)
    {
        if (bytes is not { Length: > 0 }) return null;
        try
        {
            var image = new BitmapImage();
            using var ms = new MemoryStream(bytes);
            image.BeginInit();
            image.CacheOption = BitmapCacheOption.OnLoad;
            image.DecodePixelWidth = 320;
            image.StreamSource = ms;
            image.EndInit();
            image.Freeze();
            return image;
        }
        catch (Exception e) when (e is NotSupportedException or IOException or InvalidOperationException) { return null; }
    }

    // ------------------------------------------------------------------ clipboard
    public ObservableCollection<ClipboardRow> ClipboardRows { get; } = new();
    public bool ClipboardEnabled => _settings.ClipboardHistory;
    private string _clipboardQuery = "";
    public string ClipboardQuery { get => _clipboardQuery; set { if (Set(ref _clipboardQuery, value)) RefreshClipboardRows(); } }
    public string ClipboardCountText => $"{Clipboard.Items.Count} {Loc.T("items")}";
    public System.Windows.Input.ICommand EnableClipboard => new RelayCommand(() => ClipboardHistory = true);
    public System.Windows.Input.ICommand CopyRow => new RelayCommand(p => _clipboardMonitor.CopyBack(((ClipboardRow)p!).Item));
    public System.Windows.Input.ICommand TogglePinRow => new RelayCommand(p => Clipboard.TogglePinned(((ClipboardRow)p!).Item.Id));
    public System.Windows.Input.ICommand DeleteRow => new RelayCommand(p => Clipboard.Remove(((ClipboardRow)p!).Item.Id));
    public System.Windows.Input.ICommand ClearClipboard => new RelayCommand(() => Clipboard.Clear());

    private void OnClipboardChanged(IReadOnlyList<ClipboardItem> items)
    {
        try { _clipboardFile.Save(items.Where(i => i.Kind != ClipboardKind.Image).ToList()); } catch (IOException) { }
        RefreshClipboardRows();
    }

    private void RefreshClipboardRows()
    {
        ClipboardRows.Clear();
        var rows = Clipboard.Results(_clipboardQuery).Take(50).ToList();
        for (var i = 0; i < rows.Count; i++)
            ClipboardRows.Add(new ClipboardRow(rows[i], GlyphFor(rows[i].Kind), Preview(rows[i]), i < 9 ? (i + 1).ToString() : ""));
        Raise(nameof(ClipboardCountText));
    }

    private static string GlyphFor(ClipboardKind k) => k switch
    {
        ClipboardKind.Url => "", ClipboardKind.Email => "", ClipboardKind.Color => "",
        ClipboardKind.File => "", ClipboardKind.Image => "", _ => "",
    };

    private static string Preview(ClipboardItem i)
    {
        var line = i.Kind == ClipboardKind.File ? string.Join(", ", i.Text.Split('\n').Select(Path.GetFileName)) : i.Text;
        line = string.Join(' ', line.Split(new[] { '\r', '\n', '\t' }, StringSplitOptions.RemoveEmptyEntries)).Trim();
        return line.Length > 110 ? line[..110] + "…" : line;
    }

    // ------------------------------------------------------------------ clock and system stats
    public string TimeText => DateTime.Now.ToString("t");
    public string DateText => DateTime.Now.ToString("dddd d MMMM");
    public int Cpu => _stats.CpuPercent;
    public int Memory => _stats.MemoryPercent;
    public string MemoryText => _stats.MemoryText;

    private void OnUiTick()
    {
        if (IsExpanded && IsHomeTab)
        {
            _stats.Sample();
            Raise(nameof(TimeText)); Raise(nameof(DateText)); Raise(nameof(Cpu)); Raise(nameof(Memory)); Raise(nameof(MemoryText));
            Claude.Tick(); Calendar.Rebuild();
        }
        if (IsPlaying && (IsExpanded || IsMediaMode)) RefreshPosition();
    }

    /// <summary>The 1 Hz UI ticker runs only while something visible needs it.</summary>
    private void UpdateTickers()
    {
        var needed = (IsExpanded && IsHomeTab) || (IsPlaying && (IsExpanded || IsMediaMode));
        if (needed && !_uiTick.IsEnabled)
        {
            _stats.Sample();
            _uiTick.Start();
        }
        else if (!needed) _uiTick.Stop();
        if (needed) OnUiTick();
    }

    // ------------------------------------------------------------------ helpers
    private static string FormatClock(double seconds)
    {
        var s = (int)Math.Max(seconds, 0);
        return s >= 3600 ? $"{s / 3600}:{s % 3600 / 60:00}:{s % 60:00}" : $"{s / 60}:{s % 60:00}";
    }

    public void Dispose()
    {
        _timerTick.Stop(); _uiTick.Stop(); _collapseTimer.Stop(); _noticeTimer.Stop(); _bannerTimer.Stop();
        _lyricsCts?.Cancel();
        _clipboardMonitor.Dispose();
        NowPlaying.Dispose();
        Activities.Dispose();
    }
}

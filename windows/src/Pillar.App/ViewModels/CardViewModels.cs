using System.Collections.ObjectModel;
using System.Diagnostics;
using System.Globalization;
using Pillar.App.Services;
using Pillar.Core.AIUsage;
using Pillar.Core.Persistence;
using Pillar.Core.Weather;

namespace Pillar.App.ViewModels;

public sealed record ForecastColumn(string Top, string Glyph, string Value, string Low);

/// <summary>Weather card state. Nothing is requested until the user enables it.</summary>
public sealed class WeatherViewModel : ObservableObject
{
    private readonly WeatherService _service = new();
    private readonly Func<bool> _fahrenheit;
    private WeatherPhase _phase = WeatherPhase.Off;
    private WeatherForecast? _forecast;
    private DateTimeOffset _loadedAt;
    private bool _loading;

    public Action<bool>? SetEnabled { get; set; }

    public WeatherViewModel(Func<bool> fahrenheit) => _fahrenheit = fahrenheit;

    public WeatherPhase Phase { get => _phase; private set { if (Set(ref _phase, value)) Raise(nameof(IsOff)); Raise(nameof(IsLoading)); Raise(nameof(IsDenied)); Raise(nameof(IsFailed)); Raise(nameof(IsLoaded)); } }
    public bool IsOff => Phase == WeatherPhase.Off;
    public bool IsLoading => Phase == WeatherPhase.Loading;
    public bool IsDenied => Phase == WeatherPhase.Denied;
    public bool IsFailed => Phase == WeatherPhase.Failed;
    public bool IsLoaded => Phase == WeatherPhase.Loaded;

    public string Temperature => _forecast is null ? "" : Deg(_forecast.Temperature);
    public string Description => _forecast is null ? "" : Loc.T("w" + WeatherCode.Description(_forecast.Code).Replace(" ", ""));
    public string HighLow => _forecast is null ? "" : $"{Loc.T("high")}:{Deg(_forecast.High)}  {Loc.T("low")}:{Deg(_forecast.Low)}";
    public string Glyph => _forecast is null ? "" : WeatherCode.Glyph(_forecast.Code, _forecast.IsDay);
    public ObservableCollection<ForecastColumn> Hours { get; } = new();
    public ObservableCollection<ForecastColumn> Days { get; } = new();

    private static string Deg(double v) => $"{Math.Round(v, MidpointRounding.AwayFromZero):0}°";

    public System.Windows.Input.ICommand Enable => new RelayCommand(() => { SetEnabled?.Invoke(true); _ = RefreshAsync(force: true); });
    public System.Windows.Input.ICommand OpenLocationSettings => new RelayCommand(() =>
    {
        try { Process.Start(new ProcessStartInfo("ms-settings:privacy-location") { UseShellExecute = true }); } catch (Exception e) when (e is System.ComponentModel.Win32Exception) { }
    });

    /// <summary>Loads (or reloads when older than 15 minutes). Does nothing while the setting is off.</summary>
    public async Task RefreshAsync(bool force = false)
    {
        if (_loading) return;
        if (!force && Phase == WeatherPhase.Loaded && DateTimeOffset.Now - _loadedAt < TimeSpan.FromMinutes(15)) return;
        _loading = true;
        if (Phase != WeatherPhase.Loaded) Phase = WeatherPhase.Loading;
        var (phase, forecast) = await _service.LoadAsync(_fahrenheit(), CancellationToken.None);
        _loading = false;
        if (phase == WeatherPhase.Loaded && forecast is not null) { Apply(forecast); _loadedAt = DateTimeOffset.Now; }
        else if (Phase == WeatherPhase.Loaded) return;      // keep the last good forecast when only a refresh failed
        Phase = phase;
    }

    public void Disable()
    {
        _forecast = null;
        Hours.Clear(); Days.Clear();
        Phase = WeatherPhase.Off;
    }

    private void Apply(WeatherForecast f)
    {
        _forecast = f;
        var culture = Loc.Instance.Culture;
        Hours.Clear(); Days.Clear();
        for (var i = 0; i < f.Hours.Count; i++)
            Hours.Add(new(i == 0 ? Loc.T("now") : f.Hours[i].Time.ToString("HH", culture) + " h", WeatherCode.Glyph(f.Hours[i].Code, f.Hours[i].IsDay), Deg(f.Hours[i].Temperature), ""));
        for (var i = 0; i < f.Days.Count; i++)
            Days.Add(new(i == 0 ? Loc.T("today") : culture.DateTimeFormat.GetAbbreviatedDayName(f.Days[i].Date.DayOfWeek), WeatherCode.Glyph(f.Days[i].Code), Deg(f.Days[i].High), Deg(f.Days[i].Low)));
        Raise(nameof(Temperature)); Raise(nameof(Description)); Raise(nameof(HighLow)); Raise(nameof(Glyph));
    }

    /// <summary>Called when the language changes so descriptions and day names are redrawn.</summary>
    public void Relocalize() { if (_forecast is not null) Apply(_forecast); }
}

public sealed record CalendarRow(string Title, string Detail, bool IsCurrent, double Progress, string Id);

public sealed class CalendarViewModel : ObservableObject
{
    private readonly CalendarService _service = new();
    private CalendarAccess _access = CalendarAccess.Unknown;
    private IReadOnlyList<CalendarEvent> _events = Array.Empty<CalendarEvent>();
    private bool _requested;

    public CalendarAccess Access { get => _access; private set { if (Set(ref _access, value)) { Raise(nameof(IsUnknown)); Raise(nameof(IsDenied)); Raise(nameof(IsUnavailable)); Raise(nameof(IsGranted)); Raise(nameof(IsEmpty)); } } }
    public bool IsUnknown => Access == CalendarAccess.Unknown;
    public bool IsDenied => Access == CalendarAccess.Denied;
    public bool IsUnavailable => Access == CalendarAccess.Unavailable;
    public bool IsGranted => Access == CalendarAccess.Granted && Rows.Count > 0;
    public bool IsEmpty => Access == CalendarAccess.Granted && Rows.Count == 0;
    public ObservableCollection<CalendarRow> Rows { get; } = new();

    public System.Windows.Input.ICommand Allow => new RelayCommand(() => _ = RefreshAsync(force: true));
    public System.Windows.Input.ICommand OpenCalendarSettings => new RelayCommand(() =>
    {
        try { Process.Start(new ProcessStartInfo("ms-settings:privacy-calendar") { UseShellExecute = true }); } catch (Exception e) when (e is System.ComponentModel.Win32Exception) { }
    });

    public async Task RefreshAsync(bool force = false)
    {
        // Until the user taps the button, nothing is requested.
        if (!force && !_requested) return;
        _requested = true;
        var (access, events) = await _service.LoadAsync(CancellationToken.None);
        _events = events;
        Access = access;
        Rebuild();
    }

    /// <summary>Recomputes the countdowns (cheap; no calendar access).</summary>
    public void Rebuild()
    {
        var now = DateTimeOffset.Now;
        var culture = Loc.Instance.Culture;
        Rows.Clear();
        foreach (var e in _events.Where(e => e.End > now).Take(2))
        {
            var current = e.IsCurrent(now);
            var detail = current ? $"{Math.Max((int)(e.End - now).TotalMinutes, 0)} {Loc.T("minLeft")}"
                : e.IsAllDay ? Loc.T("allDay") : e.Start.ToString("t", culture);
            var progress = current ? (now - e.Start).TotalSeconds / Math.Max((e.End - e.Start).TotalSeconds, 1) : 0;
            Rows.Add(new(e.Title, detail, current, progress, e.Id));
        }
        Raise(nameof(IsGranted)); Raise(nameof(IsEmpty));
    }
}

public sealed record LimitRow(string Name, string Percent, double Fraction, string Reset, string Level);

/// <summary>Claude usage: local token counts always (read on demand), provider limits only after opt-in.</summary>
public sealed class ClaudeViewModel : ObservableObject
{
    private sealed record BlockState(DateTimeOffset? BlockedUntil);

    private readonly JsonFileStore<BlockState> _blockStore = new("claude-limits.json");
    private readonly Func<bool> _liveEnabled;
    private UsageSummary? _summary;
    private bool _loadedLocal, _noLogs;
    private DateTimeOffset _lastLocal = DateTimeOffset.MinValue, _limitsFetchedAt = DateTimeOffset.MinValue;
    private DateTimeOffset? _blockedUntil;
    private bool _fetching;
    private ClaudeLimits? _limits;
    private LimitsFailure? _failure;
    private CancellationTokenSource? _retry;

    public Action<bool>? SetLiveEnabled { get; set; }

    public ClaudeViewModel(Func<bool> liveEnabled)
    {
        _liveEnabled = liveEnabled;
        _blockedUntil = _blockStore.Load()?.BlockedUntil;
    }

    public bool IsLoading => !_loadedLocal;
    public bool NoLogs => _loadedLocal && _noLogs;
    public bool HasData => _loadedLocal && !_noLogs;
    public bool HasLimits => _limits is not null;
    public bool ShowLocalBlock => HasData && !HasLimits;
    public bool CanConnect => HasData && !HasLimits && !_liveEnabled() && !_fetching;
    public bool ShowProblem => HasData && !HasLimits && _liveEnabled() && _failure is not null;
    public bool IsConnecting => _fetching && !HasLimits;
    public string ProblemText => _failure is null ? "" : Loc.T(_failure.Kind switch
    {
        LimitsFailureKind.NotSignedIn => "limNotSignedIn",
        LimitsFailureKind.LoginExpired => "limExpired",
        LimitsFailureKind.TokenRejected => "limRejected",
        LimitsFailureKind.RateLimited => "limRateLimited",
        _ => "limUnavailable",
    });
    public bool CanRetry => !(_blockedUntil is { } b && b > DateTimeOffset.Now);

    public ObservableCollection<LimitRow> Limits { get; } = new();
    public string BlockTokens => _summary?.Block is { } b ? Tokens(b.Usage.Total) : "";
    public double BlockFraction => _summary?.Block is { } b ? Math.Clamp(1 - (b.End - DateTimeOffset.Now).TotalSeconds / SessionBlock.Length.TotalSeconds, 0, 1) : 0;
    public bool HasBlock => _summary?.Block is not null;
    public string BlockReset => _summary?.Block is { } b ? $"{Loc.T("resetsIn")} {Duration(Math.Max((b.End - DateTimeOffset.Now).TotalSeconds, 0))} {Loc.T("estimate")}" : "";
    public string TodayText => Tokens(_summary?.Today.Total ?? 0);
    public string WeekText => Tokens(_summary?.Last7Days.Total ?? 0);
    public IReadOnlyList<double> Bars
    {
        get
        {
            var days = _summary?.Days ?? Array.Empty<UsageDay>();
            var peak = Math.Max(days.Select(d => d.Usage.Total).DefaultIfEmpty(1).Max(), 1);
            return days.Select(d => Math.Max(d.Usage.Total / (double)peak * 24, 2)).ToList();
        }
    }

    public System.Windows.Input.ICommand Connect => new RelayCommand(() => { SetLiveEnabled?.Invoke(true); _ = ReloadLimitsAsync(force: true); });
    public System.Windows.Input.ICommand Retry => new RelayCommand(() => _ = ReloadLimitsAsync(force: true));

    /// <summary>Reloads only if the data is older than a minute (the island opens often).</summary>
    public async Task ReloadIfStaleAsync()
    {
        _ = ReloadLimitsAsync();
        if (_loadedLocal && DateTimeOffset.Now - _lastLocal < TimeSpan.FromMinutes(1)) return;
        var now = DateTimeOffset.Now;
        _summary = await Task.Run(() => ClaudeUsageScanner.Load(now));
        _noLogs = _summary is null;
        _loadedLocal = true;
        _lastLocal = DateTimeOffset.Now;
        RaiseAll();
    }

    /// <summary>Updates the countdown labels (called once a second only while Home is visible).</summary>
    public void Tick()
    {
        Raise(nameof(BlockFraction)); Raise(nameof(BlockReset)); Raise(nameof(CanRetry));
        if (_limits is not null) BuildLimitRows();
    }

    public void Disconnect()
    {
        _limits = null; _failure = null; Limits.Clear();
        RaiseAll();
    }

    public async Task ReloadLimitsAsync(bool force = false)
    {
        if (!_liveEnabled()) { Disconnect(); return; }
        if (_fetching) return;
        if (_blockedUntil is { } until && until > DateTimeOffset.Now)
        {
            if (_limits is null) _failure = new(LimitsFailureKind.RateLimited, until - DateTimeOffset.Now);
            ScheduleRetry(until);
            RaiseAll();
            return;
        }
        // Automatic refreshes are spaced out; only an explicit tap may come sooner (never during a block).
        if (!force && DateTimeOffset.Now - _limitsFetchedAt < TimeSpan.FromMinutes(5)) return;
        _fetching = true; RaiseAll();
        var (limits, failure) = await ClaudeLimitsClient.FetchAsync();
        _fetching = false;
        _limitsFetchedAt = DateTimeOffset.Now;
        if (limits is not null) { _limits = limits; _failure = null; SetBlocked(null); BuildLimitRows(); }
        else if (failure is not null)
        {
            if (failure.Kind == LimitsFailureKind.RateLimited && failure.RetryAfter is { } wait) SetBlocked(DateTimeOffset.Now + wait);
            if (_limits is null || failure.Kind is LimitsFailureKind.NotSignedIn) { _limits = null; Limits.Clear(); _failure = failure; }
        }
        RaiseAll();
    }

    private void SetBlocked(DateTimeOffset? until)
    {
        _blockedUntil = until;
        try { _blockStore.Save(new BlockState(until)); } catch (System.IO.IOException) { }
        if (until is { } u) ScheduleRetry(u);
    }

    /// <summary>One pending retry at most; it only fires if live limits are still switched on.</summary>
    private void ScheduleRetry(DateTimeOffset at)
    {
        if (_retry is not null) return;
        var cts = _retry = new CancellationTokenSource();
        _ = Task.Run(async () =>
        {
            try { await Task.Delay(TimeSpan.FromSeconds(Math.Max((at - DateTimeOffset.Now).TotalSeconds, 1) + 1), cts.Token); }
            catch (TaskCanceledException) { return; }
            await System.Windows.Application.Current.Dispatcher.InvokeAsync(async () => { _retry = null; await ReloadLimitsAsync(force: true); });
        });
    }

    private void BuildLimitRows()
    {
        if (_limits is null) return;
        var now = DateTimeOffset.Now;
        Limits.Clear();
        if (_limits.FiveHour is { } a) Limits.Add(Row(Loc.T("fiveHours"), a, now, isLong: false));
        if (_limits.Weekly is { } w) Limits.Add(Row(Loc.T("week"), w, now, isLong: true));
        if (_limits.WeeklyOpus is { Utilization: > 0 } o) Limits.Add(Row("Opus", o, now, isLong: true));
    }

    private static LimitRow Row(string name, LimitWindow w, DateTimeOffset now, bool isLong)
    {
        string reset = "";
        if (w.ResetsAt is { } r)
        {
            var left = (r - now).TotalSeconds;
            reset = left <= 0 ? Loc.T("resetting")
                : isLong && left > 86_400 ? $"{Loc.T("resets")} {r.ToLocalTime().ToString("ddd HH:mm", Loc.Instance.Culture)}"
                : $"{Loc.T("resetsIn")} {Duration(left)}";
        }
        return new(name, $"{Math.Round(w.Utilization):0}%", w.Fraction, reset, w.Fraction >= 0.9 ? "red" : w.Fraction >= 0.7 ? "orange" : "normal");
    }

    private void RaiseAll()
    {
        foreach (var n in new[] { nameof(IsLoading), nameof(NoLogs), nameof(HasData), nameof(HasLimits), nameof(ShowLocalBlock), nameof(CanConnect),
                     nameof(ShowProblem), nameof(IsConnecting), nameof(ProblemText), nameof(CanRetry), nameof(BlockTokens), nameof(BlockFraction),
                     nameof(HasBlock), nameof(BlockReset), nameof(TodayText), nameof(WeekText), nameof(Bars) })
            Raise(n);
    }

    private static string Tokens(long n) => n switch
    {
        >= 1_000_000_000 => (n / 1e9).ToString("0.#", CultureInfo.InvariantCulture) + "B",
        >= 1_000_000 => (n / 1e6).ToString("0.#", CultureInfo.InvariantCulture) + "M",
        >= 1_000 => (n / 1e3).ToString("0.#", CultureInfo.InvariantCulture) + "K",
        _ => n.ToString(CultureInfo.InvariantCulture),
    };

    private static string Duration(double seconds)
    {
        var m = (int)(seconds / 60);
        return m >= 60 ? $"{m / 60}h {m % 60}m" : $"{m}m";
    }
}

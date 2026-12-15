namespace Pillar.Core.Timers;

public enum TimerKind { Countdown, Stopwatch, PomodoroFocus, PomodoroBreak }

public sealed record PillarTimer
{
    public required string Id { get; init; }
    public required string Label { get; init; }
    public TimerKind Kind { get; init; }
    /// <summary>Total length for countdowns; null for stopwatches.</summary>
    public TimeSpan? Duration { get; init; }
    public DateTimeOffset StartedAt { get; init; }
    public TimeSpan PausedTotal { get; init; }
    public DateTimeOffset? PausedAt { get; init; }

    public bool IsPaused => PausedAt is not null;

    public TimeSpan Elapsed(DateTimeOffset at)
    {
        var reference = PausedAt ?? at;
        var value = reference - StartedAt - PausedTotal;
        return value < TimeSpan.Zero ? TimeSpan.Zero : value;
    }

    public TimeSpan? Remaining(DateTimeOffset at) =>
        Duration is { } d ? Max(d - Elapsed(at), TimeSpan.Zero) : null;

    public bool IsFinished(DateTimeOffset at) => Remaining(at) is { } r && r <= TimeSpan.Zero;

    private static TimeSpan Max(TimeSpan a, TimeSpan b) => a > b ? a : b;
}

public sealed record TimerSession(string Id, string Label, TimerKind Kind, DateTimeOffset StartedAt, double Seconds, bool Completed);

/// <summary>
/// Wall-clock based timers: accuracy never depends on the UI or on tick frequency.
/// The host calls <see cref="Tick"/> once a second, and only while <see cref="HasRunning"/> is true.
/// </summary>
public sealed class TimerEngine
{
    public const int HistoryLimit = 500;
    private readonly List<PillarTimer> _timers = new();
    private readonly List<TimerSession> _history;
    private readonly Func<DateTimeOffset> _now;

    public TimerEngine(Func<DateTimeOffset>? now = null, IEnumerable<TimerSession>? history = null)
    {
        _now = now ?? (() => DateTimeOffset.UtcNow);
        _history = history?.ToList() ?? new List<TimerSession>();
    }

    public IReadOnlyList<PillarTimer> Timers => _timers;
    public IReadOnlyList<TimerSession> History => _history;
    public bool HasRunning => _timers.Any(t => !t.IsPaused);
    public DateTimeOffset Now => _now();

    public event Action? Ticked;
    public event Action<PillarTimer>? Finished;
    public event Action<IReadOnlyList<TimerSession>>? HistoryChanged;

    public PillarTimer StartCountdown(string label, TimeSpan duration, TimerKind kind = TimerKind.Countdown)
    {
        var t = new PillarTimer
        {
            Id = Guid.NewGuid().ToString(), Label = label, Kind = kind,
            Duration = duration < TimeSpan.FromSeconds(1) ? TimeSpan.FromSeconds(1) : duration, StartedAt = _now(),
        };
        _timers.Add(t);
        Ticked?.Invoke();
        return t;
    }

    public PillarTimer StartStopwatch(string label)
    {
        var t = new PillarTimer { Id = Guid.NewGuid().ToString(), Label = label, Kind = TimerKind.Stopwatch, StartedAt = _now() };
        _timers.Add(t);
        Ticked?.Invoke();
        return t;
    }

    public void Pause(string id)
    {
        var i = _timers.FindIndex(t => t.Id == id);
        if (i < 0 || _timers[i].PausedAt is not null) return;
        _timers[i] = _timers[i] with { PausedAt = _now() };
        Ticked?.Invoke();
    }

    public void Resume(string id)
    {
        var i = _timers.FindIndex(t => t.Id == id);
        if (i < 0 || _timers[i].PausedAt is not { } paused) return;
        _timers[i] = _timers[i] with { PausedTotal = _timers[i].PausedTotal + (_now() - paused), PausedAt = null };
        Ticked?.Invoke();
    }

    /// <summary>Stops a timer and records it in history (completed is true only for finished countdowns).</summary>
    public void Stop(string id)
    {
        var i = _timers.FindIndex(t => t.Id == id);
        if (i < 0) return;
        var t = _timers[i];
        _timers.RemoveAt(i);
        Record(t, completed: false);
        Ticked?.Invoke();
    }

    /// <summary>Processes timers that reached zero. Exposed for deterministic tests.</summary>
    public void Tick()
    {
        var at = _now();
        foreach (var t in _timers.Where(t => !t.IsPaused && t.IsFinished(at)).ToList())
        {
            _timers.Remove(t);
            Record(t, completed: true);
            Finished?.Invoke(t);
        }
        Ticked?.Invoke();
    }

    public void ClearHistory()
    {
        _history.Clear();
        HistoryChanged?.Invoke(_history);
    }

    /// <summary>Consecutive days (ending today or yesterday) with at least one completed focus session.</summary>
    public int FocusStreak(TimeZoneInfo? zone = null)
    {
        zone ??= TimeZoneInfo.Local;
        DateOnly Day(DateTimeOffset d) => DateOnly.FromDateTime(TimeZoneInfo.ConvertTime(d, zone).DateTime);
        var days = _history.Where(h => h.Completed && h.Kind == TimerKind.PomodoroFocus).Select(h => Day(h.StartedAt)).ToHashSet();
        var day = Day(_now());
        if (!days.Contains(day)) day = day.AddDays(-1);
        var streak = 0;
        while (days.Contains(day)) { streak++; day = day.AddDays(-1); }
        return streak;
    }

    private void Record(PillarTimer t, bool completed)
    {
        var at = _now();
        var seconds = t.Kind == TimerKind.Stopwatch || !completed
            ? t.Elapsed(at).TotalSeconds
            : (t.Duration ?? t.Elapsed(at)).TotalSeconds;
        if (seconds < 1) return;
        _history.Add(new TimerSession(t.Id, t.Label, t.Kind, t.StartedAt, seconds, completed));
        if (_history.Count > HistoryLimit) _history.RemoveRange(0, _history.Count - HistoryLimit);
        HistoryChanged?.Invoke(_history);
    }
}

/// <summary>Pomodoro cycle: focus, then a short break, with a long break every N focus sessions.</summary>
public sealed record PomodoroPlan
{
    public TimeSpan Focus { get; init; } = TimeSpan.FromMinutes(25);
    public TimeSpan ShortBreak { get; init; } = TimeSpan.FromMinutes(5);
    public TimeSpan LongBreak { get; init; } = TimeSpan.FromMinutes(15);
    public int SessionsBeforeLongBreak { get; init; } = 4;

    public (TimerKind Kind, TimeSpan Duration) NextBreak(int completedFocusSessions)
    {
        var isLong = completedFocusSessions > 0 && completedFocusSessions % SessionsBeforeLongBreak == 0;
        return (TimerKind.PomodoroBreak, isLong ? LongBreak : ShortBreak);
    }
}

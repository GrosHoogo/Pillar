namespace Pillar.Core.Activities;

/// <summary>Schedules a one-shot callback. Abstracted so tests (and the UI thread) control time.</summary>
public interface IScheduler
{
    IDisposable Schedule(TimeSpan delay, Action callback);
}

/// <summary>Default scheduler: a single <see cref="Timer"/>, marshalled to the captured synchronization context.</summary>
public sealed class TimerScheduler : IScheduler
{
    private readonly SynchronizationContext? _context = SynchronizationContext.Current;

    public IDisposable Schedule(TimeSpan delay, Action callback)
    {
        var due = delay < TimeSpan.Zero ? TimeSpan.Zero : delay;
        var timer = new Timer(_ =>
        {
            if (_context is null) callback(); else _context.Post(_ => callback(), null);
        }, null, due, Timeout.InfiniteTimeSpan);
        return timer;
    }
}

/// <summary>
/// Owns the live activities. They coexist; ordering is by priority (descending) then creation time (oldest first).
/// Expiry is event-driven: one timer sleeps until the nearest expiration instead of polling.
/// </summary>
public sealed class ActivityManager : IDisposable
{
    private readonly List<Activity> _activities = new();
    private readonly List<(string Prefix, Action<string, string> Handler)> _handlers = new();
    private readonly Func<DateTimeOffset> _now;
    private readonly IScheduler _scheduler;
    private IDisposable? _expiry;

    public ActivityManager(Func<DateTimeOffset>? now = null, IScheduler? scheduler = null)
    {
        _now = now ?? (() => DateTimeOffset.UtcNow);
        _scheduler = scheduler ?? new TimerScheduler();
    }

    /// <summary>Raised after every mutation so the island can re-evaluate its state.</summary>
    public event Action? Changed;

    public IReadOnlyList<Activity> Activities => _activities;
    public int Count => _activities.Count;
    public Activity? Top => _activities.FirstOrDefault();

    public Activity? Get(string id) => _activities.FirstOrDefault(a => a.Id == id);

    /// <summary>Routes user actions to the module that owns an activity (matched by id prefix).</summary>
    public void RegisterActionHandler(string prefix, Action<string, string> handler)
    {
        _handlers.RemoveAll(h => h.Prefix == prefix);
        _handlers.Add((prefix, handler));
    }

    public void RemoveActionHandler(string prefix) => _handlers.RemoveAll(h => h.Prefix == prefix);

    /// <summary>Dispatches an action tapped by the user. Returns false if nobody handles it.</summary>
    public bool Perform(string actionId, string activityId)
    {
        if (Get(activityId)?.Actions.Any(a => a.Id == actionId) != true) return false;
        var entry = _handlers.FirstOrDefault(h => activityId.StartsWith(h.Prefix, StringComparison.Ordinal));
        if (entry.Handler is null) return false;
        entry.Handler(activityId, actionId);
        return true;
    }

    /// <summary>Inserts an activity or replaces the one with the same id, keeping the original creation time.</summary>
    public void Upsert(Activity activity)
    {
        var index = _activities.FindIndex(a => a.Id == activity.Id);
        if (index >= 0) _activities[index] = activity with { CreatedAt = _activities[index].CreatedAt };
        else _activities.Add(activity);
        DidMutate();
    }

    /// <summary>Mutates an existing activity. Returns false if it does not exist.</summary>
    public bool Update(string id, Func<Activity, Activity> mutate)
    {
        var index = _activities.FindIndex(a => a.Id == id);
        if (index < 0) return false;
        _activities[index] = mutate(_activities[index]);
        DidMutate();
        return true;
    }

    public bool End(string id)
    {
        var removed = _activities.RemoveAll(a => a.Id == id) > 0;
        if (removed) DidMutate();
        return removed;
    }

    /// <summary>Removes activities whose expiration has passed.</summary>
    public void RemoveExpired()
    {
        var at = _now();
        if (_activities.RemoveAll(a => a.IsExpired(at)) > 0) DidMutate(); else ScheduleExpiry();
    }

    private void DidMutate()
    {
        // Stable sort: priority descending, then oldest first.
        var sorted = _activities.OrderByDescending(a => a.Priority).ThenBy(a => a.CreatedAt).ToList();
        _activities.Clear();
        _activities.AddRange(sorted);
        ScheduleExpiry();
        Changed?.Invoke();
    }

    private void ScheduleExpiry()
    {
        _expiry?.Dispose();
        _expiry = null;
        var next = _activities.Where(a => a.ExpiresAt is not null).Select(a => a.ExpiresAt!.Value).DefaultIfEmpty().Min();
        if (next == default) return;
        _expiry = _scheduler.Schedule(next - _now(), RemoveExpired);
    }

    public void Dispose() { _expiry?.Dispose(); _expiry = null; }
}

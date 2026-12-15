using Pillar.Core.Activities;

namespace Pillar.Core.Tests;

public class ActivityManagerTests
{
    private sealed class FakeScheduler : IScheduler
    {
        public TimeSpan? LastDelay;
        public Action? Callback;
        public int Disposed;
        public IDisposable Schedule(TimeSpan delay, Action callback)
        {
            LastDelay = delay; Callback = callback;
            return new Token(this);
        }
        private sealed class Token(FakeScheduler s) : IDisposable { public void Dispose() => s.Disposed++; }
    }

    private static readonly DateTimeOffset T0 = new(2026, 1, 1, 12, 0, 0, TimeSpan.Zero);

    private static Activity Make(string id, ActivityPriority p = ActivityPriority.Normal, DateTimeOffset? created = null,
        DateTimeOffset? expires = null) =>
        new() { Id = id, Title = id, Priority = p, CreatedAt = created ?? T0, ExpiresAt = expires };

    [Fact]
    public void OrdersByPriorityThenAge()
    {
        using var m = new ActivityManager(() => T0, new FakeScheduler());
        m.Upsert(Make("old", created: T0));
        m.Upsert(Make("new", created: T0.AddMinutes(1)));
        m.Upsert(Make("urgent", ActivityPriority.Critical, T0.AddMinutes(2)));
        Assert.Equal(new[] { "urgent", "old", "new" }, m.Activities.Select(a => a.Id));
    }

    [Fact]
    public void UpsertKeepsOriginalCreationDate()
    {
        using var m = new ActivityManager(() => T0, new FakeScheduler());
        m.Upsert(Make("a", created: T0));
        m.Upsert(Make("a", created: T0.AddHours(5)) with { Title = "changed" });
        Assert.Single(m.Activities);
        Assert.Equal(T0, m.Get("a")!.CreatedAt);
        Assert.Equal("changed", m.Get("a")!.Title);
    }

    [Fact]
    public void ProgressIsClamped()
    {
        Assert.Equal(1.0, Make("x") with { Progress = 7 } is { } a ? a.Progress : null);
        Assert.Equal(0.0, (Make("y") with { Progress = -3 }).Progress);
    }

    [Fact]
    public void ExpiredActivitiesAreRemovedAndNextExpiryScheduled()
    {
        var clock = T0;
        var scheduler = new FakeScheduler();
        using var m = new ActivityManager(() => clock, scheduler);
        m.Upsert(Make("soon", expires: T0.AddSeconds(30)));
        m.Upsert(Make("later", expires: T0.AddMinutes(5)));
        Assert.Equal(TimeSpan.FromSeconds(30), scheduler.LastDelay);

        clock = T0.AddSeconds(31);
        scheduler.Callback!();
        Assert.Equal(new[] { "later" }, m.Activities.Select(a => a.Id));
        Assert.Equal(TimeSpan.FromSeconds(269), scheduler.LastDelay);
    }

    [Fact]
    public void ChangedFiresOnMutations()
    {
        using var m = new ActivityManager(() => T0, new FakeScheduler());
        var count = 0;
        m.Changed += () => count++;
        m.Upsert(Make("a"));
        m.Update("a", a => a with { Title = "b" });
        m.End("a");
        Assert.Equal(3, count);
        Assert.False(m.End("missing"));
    }

    [Fact]
    public void ActionsRouteByPrefixAndOnlyWhenDeclared()
    {
        using var m = new ActivityManager(() => T0, new FakeScheduler());
        var calls = new List<string>();
        m.RegisterActionHandler("timer.", (id, action) => calls.Add($"{id}:{action}"));
        m.Upsert(Make("timer.1") with { Actions = new[] { new ActivityAction("pause", "Pause") } });
        Assert.True(m.Perform("pause", "timer.1"));
        Assert.False(m.Perform("stop", "timer.1"));
        Assert.False(m.Perform("pause", "unknown"));
        Assert.Equal(new[] { "timer.1:pause" }, calls);
    }
}

using Pillar.Core.Timers;

namespace Pillar.Core.Tests;

public class TimerEngineTests
{
    private static readonly DateTimeOffset T0 = new(2026, 3, 10, 9, 0, 0, TimeSpan.Zero);

    [Fact]
    public void CountdownFinishesByWallClockEvenWithoutTicks()
    {
        var clock = T0;
        var e = new TimerEngine(() => clock);
        var finished = new List<PillarTimer>();
        e.Finished += finished.Add;
        e.StartCountdown("tea", TimeSpan.FromMinutes(3));
        clock = T0.AddMinutes(10);                      // nothing ticked in between
        e.Tick();
        Assert.Empty(e.Timers);
        Assert.Single(finished);
        Assert.True(e.History.Single().Completed);
        Assert.Equal(180, e.History.Single().Seconds);
    }

    [Fact]
    public void PausedTimeDoesNotCount()
    {
        var clock = T0;
        var e = new TimerEngine(() => clock);
        var t = e.StartCountdown("x", TimeSpan.FromSeconds(100));
        clock = T0.AddSeconds(30); e.Pause(t.Id);
        clock = T0.AddSeconds(530); e.Resume(t.Id);
        clock = T0.AddSeconds(560);
        Assert.Equal(TimeSpan.FromSeconds(60), e.Timers[0].Elapsed(clock));
        Assert.Equal(TimeSpan.FromSeconds(40), e.Timers[0].Remaining(clock));
    }

    [Fact]
    public void HasRunningIgnoresPausedTimers()
    {
        var e = new TimerEngine(() => T0);
        var t = e.StartStopwatch("s");
        Assert.True(e.HasRunning);
        e.Pause(t.Id);
        Assert.False(e.HasRunning);
    }

    [Fact]
    public void StoppingRecordsAnIncompleteSessionAndIgnoresTrivialOnes()
    {
        var clock = T0;
        var e = new TimerEngine(() => clock);
        var a = e.StartStopwatch("a");
        clock = T0.AddSeconds(42);
        e.Stop(a.Id);
        Assert.False(e.History.Single().Completed);
        Assert.Equal(42, e.History.Single().Seconds);
        var b = e.StartStopwatch("b");
        e.Stop(b.Id);                                    // 0 s: not recorded
        Assert.Single(e.History);
    }

    [Fact]
    public void FocusStreakCountsConsecutiveDays()
    {
        var clock = T0;
        var history = new[] { 0, -1, -2, -4 }.Select(d =>
            new TimerSession(Guid.NewGuid().ToString(), "f", TimerKind.PomodoroFocus, T0.AddDays(d), 1500, true));
        var e = new TimerEngine(() => clock, history);
        Assert.Equal(3, e.FocusStreak(TimeZoneInfo.Utc));
    }

    [Fact]
    public void PomodoroTakesALongBreakEveryFourthSession()
    {
        var plan = new PomodoroPlan();
        Assert.Equal(TimeSpan.FromMinutes(5), plan.NextBreak(1).Duration);
        Assert.Equal(TimeSpan.FromMinutes(5), plan.NextBreak(3).Duration);
        Assert.Equal(TimeSpan.FromMinutes(15), plan.NextBreak(4).Duration);
        Assert.Equal(TimeSpan.FromMinutes(15), plan.NextBreak(8).Duration);
    }
}

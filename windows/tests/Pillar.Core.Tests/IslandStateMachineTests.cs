using Pillar.Core.Island;

namespace Pillar.Core.Tests;

public class IslandStateMachineTests
{
    [Fact]
    public void StartsIdleAndFollowsActivityCount()
    {
        var m = new IslandStateMachine();
        Assert.Equal(IslandState.Settled(IslandMode.Idle), m.State);
        m.Send(IslandEvent.ActivityCount(1));
        Assert.Equal(IslandMode.Compact, m.State.Destination);
        m.Send(IslandEvent.ActivityCount(3));
        Assert.Equal(IslandMode.MultiActivity, m.State.Destination);
        m.Send(IslandEvent.ActivityCount(0));
        Assert.Equal(IslandMode.Idle, m.State.Destination);
    }

    [Fact]
    public void TransitionsSettleOnFinish()
    {
        var m = new IslandStateMachine();
        m.Send(IslandEvent.ActivityCount(1));
        Assert.True(m.State.IsTransitioning);
        m.Send(IslandEvent.TransitionFinished);
        Assert.Equal(IslandState.Settled(IslandMode.Compact), m.State);
    }

    [Fact]
    public void HoverExpandsAndLeavingCollapses()
    {
        var m = new IslandStateMachine();
        m.Send(IslandEvent.Hover(true));
        Assert.Equal(IslandMode.Expanded, m.TargetMode);
        m.Send(IslandEvent.Hover(false));
        Assert.Equal(IslandMode.Idle, m.TargetMode);
    }

    [Fact]
    public void HoverDoesNothingWhenDisabled()
    {
        var m = new IslandStateMachine(hoverExpands: false);
        m.Send(IslandEvent.Hover(true));
        Assert.Equal(IslandMode.Idle, m.TargetMode);
    }

    [Fact]
    public void CollapseSuppressesHoverUntilThePointerLeaves()
    {
        var m = new IslandStateMachine();
        m.Send(IslandEvent.Hover(true));
        m.Send(IslandEvent.Collapse);
        Assert.Equal(IslandMode.Idle, m.TargetMode);
        m.Send(IslandEvent.Hover(false));
        m.Send(IslandEvent.Hover(true));
        Assert.Equal(IslandMode.Expanded, m.TargetMode);
    }

    [Fact]
    public void NotificationBeatsActivitiesButNotExpanded()
    {
        var m = new IslandStateMachine(hoverExpands: false);
        m.Send(IslandEvent.ActivityCount(2));
        m.Send(IslandEvent.NotificationPosted);
        Assert.Equal(IslandMode.Notification, m.TargetMode);
        m.Send(IslandEvent.ToggleExpanded);
        Assert.Equal(IslandMode.Expanded, m.TargetMode);
        m.Send(IslandEvent.ToggleExpanded);
        m.Send(IslandEvent.NotificationDismissed);
        Assert.Equal(IslandMode.MultiActivity, m.TargetMode);
    }

    [Fact]
    public void MediaCardShowsOnHoverWhenATrackIsLoadedBeforeExpanding()
    {
        var m = new IslandStateMachine(hoverExpands: false);
        m.Send(IslandEvent.MediaAvailability(true));
        m.Send(IslandEvent.Hover(true));
        Assert.Equal(IslandMode.Media, m.TargetMode);
        m.Send(IslandEvent.Hover(false));
        Assert.Equal(IslandMode.Idle, m.TargetMode);
        m.Send(IslandEvent.MediaPosted);
        Assert.Equal(IslandMode.Media, m.TargetMode);
        m.Send(IslandEvent.MediaDismissed);
        Assert.Equal(IslandMode.Idle, m.TargetMode);
    }

    [Fact]
    public void GeometryCentersOnTheMonitorAndScalesWithinBounds()
    {
        var monitor = new Rect(0, 0, 1920, 1080);
        var size = IslandGeometry.SizeFor(IslandMode.Expanded);
        var frame = IslandGeometry.Frame(size, monitor);
        Assert.Equal(monitor.MidX, frame.MidX, 6);
        Assert.Equal(IslandGeometry.TopGap, frame.Y);
        Assert.Equal(size.Width * 1.5, IslandGeometry.SizeFor(IslandMode.Expanded, 99).Width, 6);
        Assert.Equal(IslandGeometry.PillIdle.Width * 0.7, IslandGeometry.SizeFor(IslandMode.Idle, 0.1).Width, 6);
    }
}

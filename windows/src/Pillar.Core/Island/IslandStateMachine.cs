namespace Pillar.Core.Island;

public enum IslandEventKind
{
    ActivityCountChanged, HoverChanged, ToggleExpanded, Collapse, NotificationPosted, NotificationDismissed,
    MediaPosted, MediaAvailabilityChanged, MediaDismissed, TransitionFinished,
}

/// <summary>An input to the island state machine.</summary>
public readonly record struct IslandEvent(IslandEventKind Kind, int Count = 0, bool Flag = false)
{
    public static IslandEvent ActivityCount(int count) => new(IslandEventKind.ActivityCountChanged, Count: count);
    public static IslandEvent Hover(bool hovering) => new(IslandEventKind.HoverChanged, Flag: hovering);
    public static IslandEvent MediaAvailability(bool available) => new(IslandEventKind.MediaAvailabilityChanged, Flag: available);
    public static readonly IslandEvent ToggleExpanded = new(IslandEventKind.ToggleExpanded);
    /// <summary>Explicit collapse (click outside, Escape). Suppresses hover-expansion until the pointer leaves.</summary>
    public static readonly IslandEvent Collapse = new(IslandEventKind.Collapse);
    public static readonly IslandEvent NotificationPosted = new(IslandEventKind.NotificationPosted);
    public static readonly IslandEvent NotificationDismissed = new(IslandEventKind.NotificationDismissed);
    public static readonly IslandEvent MediaPosted = new(IslandEventKind.MediaPosted);
    public static readonly IslandEvent MediaDismissed = new(IslandEventKind.MediaDismissed);
    public static readonly IslandEvent TransitionFinished = new(IslandEventKind.TransitionFinished);
}

/// <summary>
/// Pure state machine deciding which mode the island presents.
/// Precedence: expanded > notification > media (banner, or hover while a track is loaded) > (multi-activity | compact | idle).
/// </summary>
public sealed class IslandStateMachine
{
    private bool _hoverSuppressed;
    private bool _hoverExpands;

    public IslandStateMachine(bool hoverExpands = true) => _hoverExpands = hoverExpands;

    public IslandState State { get; private set; } = IslandState.Settled(IslandMode.Idle);
    public int ActivityCount { get; private set; }
    public bool IsHovering { get; private set; }
    public bool IsPinnedExpanded { get; private set; }
    public bool HasNotification { get; private set; }
    public bool HasMediaBanner { get; private set; }
    public bool IsMediaAvailable { get; private set; }

    public bool HoverExpands
    {
        get => _hoverExpands;
        set { _hoverExpands = value; Evaluate(); }
    }

    /// <summary>The mode implied by the current inputs.</summary>
    public IslandMode TargetMode
    {
        get
        {
            if (IsPinnedExpanded || (HoverExpands && IsHovering && !_hoverSuppressed)) return IslandMode.Expanded;
            if (HasNotification) return IslandMode.Notification;
            if (HasMediaBanner || (IsMediaAvailable && IsHovering && !_hoverSuppressed)) return IslandMode.Media;
            return ActivityCount switch { 0 => IslandMode.Idle, 1 => IslandMode.Compact, _ => IslandMode.MultiActivity };
        }
    }

    public void Send(IslandEvent e)
    {
        switch (e.Kind)
        {
            case IslandEventKind.ActivityCountChanged: ActivityCount = Math.Max(e.Count, 0); break;
            case IslandEventKind.HoverChanged:
                IsHovering = e.Flag;
                if (!e.Flag) _hoverSuppressed = false;
                break;
            case IslandEventKind.ToggleExpanded:
                IsPinnedExpanded = !IsPinnedExpanded;
                if (!IsPinnedExpanded) _hoverSuppressed = IsHovering;
                break;
            case IslandEventKind.Collapse:
                IsPinnedExpanded = false;
                _hoverSuppressed = IsHovering;
                break;
            case IslandEventKind.NotificationPosted: HasNotification = true; break;
            case IslandEventKind.NotificationDismissed: HasNotification = false; break;
            case IslandEventKind.MediaPosted: HasMediaBanner = true; break;
            case IslandEventKind.MediaAvailabilityChanged: IsMediaAvailable = e.Flag; break;
            case IslandEventKind.MediaDismissed: HasMediaBanner = false; break;
            case IslandEventKind.TransitionFinished:
                if (State.IsTransitioning) State = IslandState.Settled(State.Destination);
                break;
        }
        Evaluate();
    }

    private void Evaluate()
    {
        var target = TargetMode;
        if (target == State.Destination) return;
        State = IslandState.Transitioning(State.Destination, target);
    }
}

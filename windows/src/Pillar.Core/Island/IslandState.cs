namespace Pillar.Core.Island;

/// <summary>The presentation modes of the island.</summary>
public enum IslandMode { Idle, Compact, Expanded, Notification, Media, MultiActivity }

/// <summary>Either resting in a mode, or animating towards another one.</summary>
public readonly record struct IslandState(IslandMode Mode, IslandMode? Target = null)
{
    public static IslandState Settled(IslandMode mode) => new(mode);
    public static IslandState Transitioning(IslandMode from, IslandMode to) => new(from, to);

    public bool IsTransitioning => Target is not null;
    /// <summary>The mode the island is in or heading to.</summary>
    public IslandMode Destination => Target ?? Mode;
}

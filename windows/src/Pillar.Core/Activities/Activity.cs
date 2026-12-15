namespace Pillar.Core.Activities;

/// <summary>Relative importance of an activity. Higher priorities are shown first.</summary>
public enum ActivityPriority { Low = 0, Normal = 1, High = 2, Critical = 3 }

public enum ActivityState { Active, Paused, Completed, Failed }

/// <summary>A user-triggerable action attached to an activity (for example "Pause").</summary>
public sealed record ActivityAction(string Id, string Title, string? Glyph = null, bool IsDestructive = false);

/// <summary>A live activity shown on the island (music, timer, download, build, ...).</summary>
public sealed record Activity
{
    public required string Id { get; init; }
    public required string Title { get; init; }
    public string? Subtitle { get; init; }
    /// <summary>Segoe Fluent Icons / MDL2 glyph, or any short symbol string.</summary>
    public string Glyph { get; init; } = "";
    private readonly double? _progress;
    /// <summary>Fraction in 0..1, or null for indeterminate.</summary>
    public double? Progress { get => _progress; init => _progress = value is null ? null : Math.Clamp(value.Value, 0, 1); }
    public ActivityPriority Priority { get; init; } = ActivityPriority.Normal;
    public DateTimeOffset CreatedAt { get; init; } = DateTimeOffset.UtcNow;
    public DateTimeOffset? ExpiresAt { get; init; }
    public ActivityState State { get; init; } = ActivityState.Active;
    public IReadOnlyList<ActivityAction> Actions { get; init; } = Array.Empty<ActivityAction>();

    public bool IsExpired(DateTimeOffset at) => ExpiresAt is { } e && e <= at;
}

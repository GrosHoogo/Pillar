namespace Pillar.Core.Settings;

public enum IslandTheme { Midnight, Graphite, Ocean, Forest, Sunset, Violet }
public enum AppLanguage { System, English, French }

/// <summary>User preferences. Unknown or missing keys fall back to defaults, so older files keep loading.</summary>
public sealed record PillarSettings
{
    public bool HoverToOpen { get; init; } = true;
    /// <summary>Seconds the pointer may be outside before the island collapses.</summary>
    public double CollapseDelay { get; init; } = 0.3;
    public double Scale { get; init; } = 1.0;
    public double HorizontalOffset { get; init; } = 0;
    public IslandTheme Theme { get; init; } = IslandTheme.Midnight;
    public AppLanguage Language { get; init; } = AppLanguage.System;
    public bool ClipboardHistory { get; init; } = false;
    public bool ShowLyrics { get; init; } = false;
    public bool LaunchAtLogin { get; init; } = false;
    public bool OnboardingCompleted { get; init; } = false;
}

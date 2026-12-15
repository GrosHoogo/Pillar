namespace Pillar.Core.Settings;

public enum IslandTheme { Midnight, Graphite, Ocean, Forest, Sunset, Violet }
public enum AppLanguage { System, English, French }

/// <summary>Silhouette of the island. Windows has no notch, so Automatic is the floating pill.</summary>
public enum IslandStyle { Automatic, Flat, Pill }

/// <summary>User preferences. Unknown or missing keys fall back to defaults, so older files keep loading.</summary>
public sealed record PillarSettings
{
    public bool HoverToOpen { get; init; } = true;
    /// <summary>Seconds the pointer may be outside before the island collapses.</summary>
    public double CollapseDelay { get; init; } = 0.3;
    public double Scale { get; init; } = 1.0;
    public double HorizontalOffset { get; init; } = 0;
    public IslandTheme Theme { get; init; } = IslandTheme.Midnight;
    public IslandStyle Style { get; init; } = IslandStyle.Automatic;
    public AppLanguage Language { get; init; } = AppLanguage.System;
    public bool ClipboardHistory { get; init; } = false;
    public bool ShowLyrics { get; init; } = false;
    /// <summary>Weather card: uses your approximate location and open-meteo.com. Off by default.</summary>
    public bool WeatherEnabled { get; init; } = false;
    public bool Fahrenheit { get; init; } = false;
    /// <summary>Real Claude usage limits: reads Claude Code's login file and asks api.anthropic.com. Off by default.</summary>
    public bool ClaudeLiveLimits { get; init; } = false;
    public bool SwipeBetweenTabs { get; init; } = true;
    public bool SwipeToOpen { get; init; } = false;
    /// <summary>Flips the swipe direction for touchpads configured the other way.</summary>
    public bool ReverseSwipes { get; init; } = false;
    public Island.GestureSensitivity GestureSensitivity { get; init; } = Island.GestureSensitivity.Medium;
    public bool LaunchAtLogin { get; init; } = false;
    public bool OnboardingCompleted { get; init; } = false;
    /// <summary>Explicit per-module choices (module id to enabled). Missing ids use the module default.</summary>
    public Dictionary<string, bool> ModuleOverrides { get; init; } = new();
}

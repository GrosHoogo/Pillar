import Foundation

/// Which display hosts the island.
public enum DisplayPreference: Codable, Hashable, Sendable {
    /// The built-in notched display if present, otherwise the main display.
    case automatic
    case main
    /// A specific `CGDirectDisplayID`.
    case specific(UInt32)
}

/// User preferences. Decoding is tolerant so older/newer files never crash the app.
public struct PillarSettings: Codable, Equatable, Sendable {
    /// Off by default: the big island opens on double-click so it never pops up by accident.
    public var hoverToExpand = false
    /// Seconds the pointer must be away before the island collapses.
    public var autoCollapseDelay: Double = 0.6
    public var display: DisplayPreference = .automatic
    /// Multiplier applied to island sizes (clamped by `IslandGeometry`).
    public var sizeScale: Double = 1.0
    public var horizontalOffset: Double = 0
    public var onboardingCompleted = false
    /// Fetch synced lyrics from lrclib.net (sends artist/title/album/duration of the current track). Off by default.
    public var showLyrics = false
    /// Weather card: uses your approximate location and open-meteo.com. Off by default.
    public var weatherEnabled = false
    /// Explicit per-module choices (module id → enabled). Missing ids use the module default.
    public var moduleOverrides: [String: Bool] = [:]

    public init() {}

    private enum CodingKeys: String, CodingKey {
        case hoverToExpand, autoCollapseDelay, display, sizeScale, horizontalOffset, onboardingCompleted, moduleOverrides, showLyrics, weatherEnabled
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = PillarSettings()
        hoverToExpand = try c.decodeIfPresent(Bool.self, forKey: .hoverToExpand) ?? d.hoverToExpand
        autoCollapseDelay = try c.decodeIfPresent(Double.self, forKey: .autoCollapseDelay) ?? d.autoCollapseDelay
        display = try c.decodeIfPresent(DisplayPreference.self, forKey: .display) ?? d.display
        sizeScale = try c.decodeIfPresent(Double.self, forKey: .sizeScale) ?? d.sizeScale
        horizontalOffset = try c.decodeIfPresent(Double.self, forKey: .horizontalOffset) ?? d.horizontalOffset
        onboardingCompleted = try c.decodeIfPresent(Bool.self, forKey: .onboardingCompleted) ?? d.onboardingCompleted
        showLyrics = try c.decodeIfPresent(Bool.self, forKey: .showLyrics) ?? d.showLyrics
        weatherEnabled = try c.decodeIfPresent(Bool.self, forKey: .weatherEnabled) ?? d.weatherEnabled
        moduleOverrides = try c.decodeIfPresent([String: Bool].self, forKey: .moduleOverrides) ?? d.moduleOverrides
    }
}

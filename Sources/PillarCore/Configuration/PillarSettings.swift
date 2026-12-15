import Foundation

/// Which display hosts the island.
public enum DisplayPreference: Codable, Hashable, Sendable {
    /// The built-in notched display if present, otherwise the main display.
    case automatic
    case main
    /// A specific `CGDirectDisplayID`.
    case specific(UInt32)
}

/// Silhouette of the island.
public enum IslandStyle: String, Codable, CaseIterable, Sendable {
    /// Notch silhouette on a notched display, floating pill elsewhere.
    case automatic
    /// Flat top that merges with the notch / menu bar.
    case notch
    /// Fully rounded capsule floating just below the top edge.
    case pill
}

/// Color theme of the expanded island.
public enum IslandTheme: String, Codable, CaseIterable, Sendable {
    case midnight, graphite, ocean, forest, sunset, violet
}

/// Interface language. `system` follows macOS and falls back to English.
public enum AppLanguage: String, Codable, CaseIterable, Sendable {
    case system, english, french

    /// Languages Pillar ships translations for.
    public static let supported = ["en", "fr"]

    /// Language code (`"en"` / `"fr"`) to use, given the system's preferred languages.
    public func resolvedCode(preferred: [String] = Locale.preferredLanguages) -> String {
        switch self {
        case .english: return "en"
        case .french: return "fr"
        case .system:
            for tag in preferred {
                let code = String(tag.prefix { $0 != "-" && $0 != "_" }).lowercased()
                if Self.supported.contains(code) { return code }
            }
            return "en"
        }
    }
}

/// How the big island is opened with the pointer.
public enum ExpandTrigger: String, Codable, CaseIterable, Sendable {
    case doubleClick, click
}

/// How far a two-finger swipe must travel before it counts.
public enum GestureSensitivity: String, Codable, CaseIterable, Sendable {
    case low, medium, high

    /// Travel in points of scroll delta.
    public var threshold: Double {
        switch self {
        case .low: 90
        case .medium: 55
        case .high: 30
        }
    }
}

extension CaseIterable where Self: Equatable {
    /// The next case, wrapping around (used by "cycle" controls).
    public var next: Self {
        let all = Array(Self.allCases)
        let i = all.firstIndex(of: self) ?? 0
        return all[(i + 1) % all.count]
    }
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
    public var islandStyle: IslandStyle = .automatic
    public var theme: IslandTheme = .midnight
    public var language: AppLanguage = .system
    public var expandTrigger: ExpandTrigger = .doubleClick
    /// Two-finger horizontal swipe over the open island switches tab.
    public var swipeBetweenTabs = true
    /// Two-finger vertical swipe over the island opens (down) or closes (up) it. Off by default.
    public var swipeToOpen = false
    public var gestureSensitivity: GestureSensitivity = .medium
    /// Explicit per-module choices (module id → enabled). Missing ids use the module default.
    public var moduleOverrides: [String: Bool] = [:]

    public init() {}

    private enum CodingKeys: String, CodingKey {
        case hoverToExpand, autoCollapseDelay, display, sizeScale, horizontalOffset, onboardingCompleted, moduleOverrides, showLyrics, weatherEnabled
        case islandStyle, theme, language, expandTrigger, swipeBetweenTabs, swipeToOpen, gestureSensitivity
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
        islandStyle = (try? c.decodeIfPresent(IslandStyle.self, forKey: .islandStyle)) ?? d.islandStyle
        theme = (try? c.decodeIfPresent(IslandTheme.self, forKey: .theme)) ?? d.theme
        language = (try? c.decodeIfPresent(AppLanguage.self, forKey: .language)) ?? d.language
        expandTrigger = (try? c.decodeIfPresent(ExpandTrigger.self, forKey: .expandTrigger)) ?? d.expandTrigger
        swipeBetweenTabs = try c.decodeIfPresent(Bool.self, forKey: .swipeBetweenTabs) ?? d.swipeBetweenTabs
        swipeToOpen = try c.decodeIfPresent(Bool.self, forKey: .swipeToOpen) ?? d.swipeToOpen
        gestureSensitivity = (try? c.decodeIfPresent(GestureSensitivity.self, forKey: .gestureSensitivity)) ?? d.gestureSensitivity
    }
}

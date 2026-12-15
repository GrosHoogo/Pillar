import Foundation

/// The presentation modes of the island.
public enum IslandMode: Equatable, Sendable {
    case idle
    case compact
    case expanded
    case notification
    /// Track-change banner with artwork, progress and controls.
    case media
    case multiActivity
}

/// Either resting in a mode, or animating towards another one.
public enum IslandState: Equatable, Sendable {
    case settled(IslandMode)
    case transitioning(from: IslandMode, to: IslandMode)

    /// The mode the island is in or heading to.
    public var destination: IslandMode {
        switch self {
        case .settled(let mode): mode
        case .transitioning(_, let to): to
        }
    }

    public var isTransitioning: Bool {
        if case .transitioning = self { true } else { false }
    }
}

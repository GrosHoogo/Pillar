import Foundation

/// Pure state machine deciding which mode the island should present.
///
/// Precedence: expanded > notification > media (banner, or hover while a track is loaded) > (multiActivity | compact | idle).
public struct IslandStateMachine: Equatable, Sendable {
    public enum Event: Equatable, Sendable {
        case activityCountChanged(Int)
        case hoverChanged(Bool)
        case toggleExpanded
        /// Explicit collapse (click outside, Escape). Suppresses hover-expansion until the pointer leaves.
        case collapse
        case notificationPosted
        case notificationDismissed
        case mediaPosted
        /// A track is loaded in a supported player: hovering then shows the small media card.
        case mediaAvailabilityChanged(Bool)
        case mediaDismissed
        case transitionFinished
    }

    public private(set) var state: IslandState = .settled(.idle)
    public private(set) var activityCount = 0
    public private(set) var isHovering = false
    public private(set) var isPinnedExpanded = false
    public private(set) var hasNotification = false
    public private(set) var hasMediaBanner = false
    public private(set) var isMediaAvailable = false
    private var hoverSuppressed = false

    public var hoverExpands: Bool {
        didSet { evaluate() }
    }

    public init(hoverExpands: Bool = true) {
        self.hoverExpands = hoverExpands
    }

    /// The mode implied by the current inputs.
    public var targetMode: IslandMode {
        if isPinnedExpanded || (hoverExpands && isHovering && !hoverSuppressed) { return .expanded }
        if hasNotification { return .notification }
        if hasMediaBanner || (isMediaAvailable && isHovering && !hoverSuppressed) { return .media }
        switch activityCount {
        case 0: return .idle
        case 1: return .compact
        default: return .multiActivity
        }
    }

    public mutating func send(_ event: Event) {
        switch event {
        case .activityCountChanged(let count):
            activityCount = max(count, 0)
        case .hoverChanged(let hovering):
            isHovering = hovering
            if !hovering { hoverSuppressed = false }
        case .toggleExpanded:
            isPinnedExpanded.toggle()
            if !isPinnedExpanded { hoverSuppressed = isHovering }
        case .collapse:
            isPinnedExpanded = false
            hoverSuppressed = isHovering
        case .notificationPosted:
            hasNotification = true
        case .notificationDismissed:
            hasNotification = false
        case .mediaPosted:
            hasMediaBanner = true
        case .mediaAvailabilityChanged(let available):
            isMediaAvailable = available
        case .mediaDismissed:
            hasMediaBanner = false
        case .transitionFinished:
            if case .transitioning(_, let to) = state { state = .settled(to) }
        }
        evaluate()
    }

    private mutating func evaluate() {
        let target = targetMode
        guard target != state.destination else { return }
        state = .transitioning(from: state.destination, to: target)
    }
}

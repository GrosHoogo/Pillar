import Foundation

/// Decides whether a (level, muted) reading is a user-visible change worth a HUD.
public struct HUDLevelTracker: Sendable {
    public var minimumDelta: Double
    private var last: (level: Double, muted: Bool)?

    public init(minimumDelta: Double = 0.005) { self.minimumDelta = minimumDelta }

    /// Returns `true` when the HUD should be shown. The first reading only sets the baseline.
    public mutating func update(level: Double, muted: Bool) -> Bool {
        defer { last = (level, muted) }
        guard let last else { return false }
        return last.muted != muted || abs(last.level - level) >= minimumDelta
    }

    public mutating func reset() { last = nil }
}

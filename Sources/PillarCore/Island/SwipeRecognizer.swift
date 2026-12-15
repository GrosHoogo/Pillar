import Foundation

/// Turns a stream of two-finger scroll deltas into at most one deliberate swipe per gesture.
///
/// Deltas are expected in *finger* direction (positive x = fingers moved right, positive y = fingers
/// moved down); the caller normalizes for the user's "natural scrolling" setting.
public struct SwipeRecognizer: Sendable {
    public enum Direction: Equatable, Sendable { case left, right, up, down }

    public var threshold: Double
    /// Minimum seconds between two recognized swipes.
    public var cooldown: TimeInterval
    /// The dominant axis must be this many times larger than the other one.
    public var dominance: Double = 1.6

    private var dx = 0.0
    private var dy = 0.0
    private var fired = false
    private var lastFire: TimeInterval = -.infinity

    public init(threshold: Double, cooldown: TimeInterval = 0.4) {
        self.threshold = threshold
        self.cooldown = cooldown
    }

    public mutating func begin() { dx = 0; dy = 0; fired = false }
    public mutating func end() { dx = 0; dy = 0; fired = false }

    /// Feeds one scroll event; returns a direction the first time the gesture qualifies.
    public mutating func add(dx ddx: Double, dy ddy: Double, at time: TimeInterval) -> Direction? {
        guard !fired else { return nil }
        dx += ddx
        dy += ddy
        guard time - lastFire >= cooldown else { return nil }
        let ax = abs(dx), ay = abs(dy)
        let direction: Direction?
        if ax >= threshold, ax >= ay * dominance {
            direction = dx < 0 ? .left : .right
        } else if ay >= threshold, ay >= ax * dominance {
            direction = dy < 0 ? .up : .down
        } else {
            direction = nil
        }
        if direction != nil { fired = true; lastFire = time }
        return direction
    }
}

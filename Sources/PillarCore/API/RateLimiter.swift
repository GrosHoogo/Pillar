import Foundation

/// Token bucket. Time is injected so tests are deterministic.
public struct RateLimiter: Sendable {
    public let capacity: Double
    public let refillPerSecond: Double
    private var tokens: Double
    private var last: Date?

    public init(capacity: Double = 40, refillPerSecond: Double = 20) {
        self.capacity = capacity
        self.refillPerSecond = refillPerSecond
        self.tokens = capacity
    }

    public mutating func allow(at now: Date = Date()) -> Bool {
        if let last { tokens = min(capacity, tokens + now.timeIntervalSince(last) * refillPerSecond) }
        last = now
        guard tokens >= 1 else { return false }
        tokens -= 1
        return true
    }
}

import Foundation

public struct BatterySnapshot: Equatable, Sendable {
    public var percent: Int
    public var isOnACPower: Bool
    public var isCharging: Bool
    public var isFullyCharged: Bool

    public init(percent: Int, isOnACPower: Bool, isCharging: Bool, isFullyCharged: Bool) {
        self.percent = min(max(percent, 0), 100)
        self.isOnACPower = isOnACPower
        self.isCharging = isCharging
        self.isFullyCharged = isFullyCharged
    }
}

public enum BatteryEvent: Equatable, Sendable {
    case pluggedIn
    case unplugged
    case low(percent: Int)
    case critical(percent: Int)
    case fullyCharged
    /// Battery recovered (charging or above thresholds); clears low-battery alerts.
    case recovered
}

/// Turns a stream of battery snapshots into discrete events. The first snapshot only sets the baseline.
public struct BatteryEventDetector: Sendable {
    public var lowThreshold: Int
    public var criticalThreshold: Int
    private var previous: BatterySnapshot?
    private var lowFired = false
    private var criticalFired = false

    public init(lowThreshold: Int = 20, criticalThreshold: Int = 10) {
        self.lowThreshold = lowThreshold
        self.criticalThreshold = criticalThreshold
    }

    public mutating func ingest(_ s: BatterySnapshot) -> [BatteryEvent] {
        defer { previous = s }
        var events: [BatteryEvent] = []

        if let p = previous {
            if !p.isOnACPower && s.isOnACPower { events.append(.pluggedIn) }
            if p.isOnACPower && !s.isOnACPower { events.append(.unplugged) }
            if s.isOnACPower && s.isFullyCharged && !p.isFullyCharged { events.append(.fullyCharged) }
        }

        if s.isOnACPower || s.percent > lowThreshold {
            if lowFired || criticalFired { events.append(.recovered) }
            lowFired = false
            criticalFired = false
        } else {
            if s.percent <= criticalThreshold, !criticalFired {
                criticalFired = true
                lowFired = true
                events.append(.critical(percent: s.percent))
            } else if s.percent <= lowThreshold, !lowFired {
                lowFired = true
                events.append(.low(percent: s.percent))
            }
        }
        return events
    }
}

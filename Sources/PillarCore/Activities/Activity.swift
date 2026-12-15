import Foundation

/// Relative importance of an activity. Higher priorities are shown first.
public enum ActivityPriority: Int, Comparable, Codable, Sendable, CaseIterable {
    case low = 0, normal, high, critical

    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }
}

public enum ActivityState: String, Codable, Sendable {
    case active, paused, completed, failed
}

/// A user-triggerable action attached to an activity (e.g. "Pause", "Cancel").
public struct ActivityAction: Identifiable, Codable, Equatable, Sendable {
    public let id: String
    public var title: String
    public var systemImage: String?
    public var isDestructive: Bool

    public init(id: String, title: String, systemImage: String? = nil, isDestructive: Bool = false) {
        self.id = id
        self.title = title
        self.systemImage = systemImage
        self.isDestructive = isDestructive
    }
}

/// A live activity displayed on the island (music, timer, download, build, ...).
public struct Activity: Identifiable, Codable, Equatable, Sendable {
    public let id: String
    public var title: String
    public var subtitle: String?
    /// SF Symbol name.
    public var iconSystemName: String
    /// Fraction in 0...1, or `nil` for indeterminate / no progress.
    public var progress: Double? {
        didSet { progress = progress.map { min(max($0, 0), 1) } }
    }
    public var priority: ActivityPriority
    public let createdAt: Date
    public var expiresAt: Date?
    public var state: ActivityState
    public var actions: [ActivityAction]

    public init(
        id: String = UUID().uuidString,
        title: String,
        subtitle: String? = nil,
        iconSystemName: String = "circle.dashed",
        progress: Double? = nil,
        priority: ActivityPriority = .normal,
        createdAt: Date = Date(),
        expiresAt: Date? = nil,
        state: ActivityState = .active,
        actions: [ActivityAction] = []
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.iconSystemName = iconSystemName
        self.progress = progress.map { min(max($0, 0), 1) }
        self.priority = priority
        self.createdAt = createdAt
        self.expiresAt = expiresAt
        self.state = state
        self.actions = actions
    }

    public func isExpired(at date: Date) -> Bool {
        guard let expiresAt else { return false }
        return expiresAt <= date
    }
}

import Foundation

/// A transient banner on the island. `level` (0...1) turns it into a HUD with a gauge.
public struct IslandNotice: Equatable, Sendable {
    public let title: String
    public let subtitle: String?
    public let systemImage: String
    public let level: Double?

    public init(title: String, subtitle: String? = nil, systemImage: String, level: Double? = nil) {
        self.title = title
        self.subtitle = subtitle
        self.systemImage = systemImage
        self.level = level.map { min(max($0, 0), 1) }
    }
}

public struct ModuleDescriptor: Equatable, Sendable, Identifiable {
    public let id: String
    public let name: String
    public let systemImage: String
    public let summary: String
    public let defaultEnabled: Bool

    public init(id: String, name: String, systemImage: String, summary: String, defaultEnabled: Bool = true) {
        self.id = id
        self.name = name
        self.systemImage = systemImage
        self.summary = summary
        self.defaultEnabled = defaultEnabled
    }
}

/// What a module may use to talk to the island. Modules get nothing else.
@MainActor
public struct ModuleContext {
    public let activities: ActivityManager
    public let presentNotice: (IslandNotice) -> Void
    /// Shows the track-change media banner.
    public let presentMedia: () -> Void

    public init(activities: ActivityManager, presentNotice: @escaping (IslandNotice) -> Void,
                presentMedia: @escaping () -> Void = {}) {
        self.activities = activities
        self.presentNotice = presentNotice
        self.presentMedia = presentMedia
    }
}

/// A self-contained, independently toggleable feature.
@MainActor
public protocol PillarModule: AnyObject {
    var descriptor: ModuleDescriptor { get }
    func start(context: ModuleContext)
    func stop()
}

/// Starts and stops modules according to the user's enabled set.
@MainActor
public final class ModuleRegistry {
    public private(set) var modules: [any PillarModule] = []
    public private(set) var running: Set<String> = []
    private let context: ModuleContext

    public init(context: ModuleContext) { self.context = context }

    public func register(_ module: any PillarModule) {
        precondition(!modules.contains { $0.descriptor.id == module.descriptor.id }, "Duplicate module id")
        modules.append(module)
    }

    public func module(id: String) -> (any PillarModule)? {
        modules.first { $0.descriptor.id == id }
    }

    /// `overrides` maps module id → explicit user choice; missing ids use the descriptor default.
    public func apply(overrides: [String: Bool]) {
        for module in modules {
            let d = module.descriptor
            let enabled = overrides[d.id] ?? d.defaultEnabled
            if enabled, !running.contains(d.id) {
                module.start(context: context)
                running.insert(d.id)
            } else if !enabled, running.contains(d.id) {
                module.stop()
                running.remove(d.id)
            }
        }
    }

    public func stopAll() {
        for module in modules where running.contains(module.descriptor.id) { module.stop() }
        running.removeAll()
    }
}

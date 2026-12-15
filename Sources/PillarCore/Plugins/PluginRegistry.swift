import Foundation

public enum PluginPermission: String, Codable, Sendable, CaseIterable {
    /// May publish live activities to the island.
    case activities
    /// May show transient notices.
    case notifications
}

public struct PluginManifest: Codable, Equatable, Sendable, Identifiable {
    public let id: String
    public var name: String
    public var version: String
    public var permissions: Set<PluginPermission>

    public init(id: String, name: String, version: String, permissions: Set<PluginPermission>) {
        self.id = id; self.name = name; self.version = version; self.permissions = permissions
    }
}

public enum PluginError: Error, Equatable, Sendable {
    case invalidIdentifier, invalidName, tooManyPlugins, notRegistered, permissionDenied(PluginPermission)
}

/// Plugins declare permissions up front and can only use what they declared.
@MainActor
public final class PluginRegistry {
    public private(set) var manifests: [String: PluginManifest] = [:]
    public static let maxPlugins = 32

    public init() {}

    public static func isValidID(_ id: String) -> Bool {
        id.range(of: #"^[a-z0-9][a-z0-9.\-]{0,40}$"#, options: .regularExpression) != nil
    }

    public func register(_ manifest: PluginManifest) throws {
        guard Self.isValidID(manifest.id) else { throw PluginError.invalidIdentifier }
        let name = manifest.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, name.count <= 60, manifest.version.count <= 20 else { throw PluginError.invalidName }
        guard manifests[manifest.id] != nil || manifests.count < Self.maxPlugins else { throw PluginError.tooManyPlugins }
        manifests[manifest.id] = manifest
    }

    public func unregister(id: String) { manifests[id] = nil }

    public func authorize(plugin id: String, for permission: PluginPermission) throws {
        guard let m = manifests[id] else { throw PluginError.notRegistered }
        guard m.permissions.contains(permission) else { throw PluginError.permissionDenied(permission) }
    }
}

import Foundation

/// Request handling for the local developer API (transport-independent, fully testable).
///
/// Security model: bearer token (constant-time comparison), loopback `Host` only (DNS-rebinding defence),
/// requests carrying an `Origin` header are refused (browser CSRF defence), strict payload validation,
/// per-plugin permissions and namespacing, and a global rate limit.
@MainActor
public final class LocalAPIHandler {
    private let token: String
    private let plugins: PluginRegistry
    private let activities: ActivityManager
    private let notify: (IslandNotice) -> Void
    private let now: @Sendable () -> Date
    private var limiter = RateLimiter()

    public static let maxActivitiesPerPlugin = 8
    public static let version = "1"

    public init(token: String, plugins: PluginRegistry, activities: ActivityManager,
                notify: @escaping (IslandNotice) -> Void, now: @escaping @Sendable () -> Date = { Date() }) {
        self.token = token; self.plugins = plugins; self.activities = activities
        self.notify = notify; self.now = now
    }

    public func handle(_ request: HTTPRequest) -> HTTPResponse {
        guard limiter.allow(at: now()) else { return .error(429, "rate limit exceeded") }
        guard request.headers["origin"] == nil else { return .error(403, "browser requests are not allowed") }
        guard let host = request.headers["host"], Self.isLoopbackHost(host) else { return .error(403, "invalid host") }
        guard Self.constantTimeEquals(request.headers["authorization"] ?? "", "Bearer " + token) else {
            return .error(401, "missing or invalid token")
        }

        let parts = request.path.split(separator: "/").map(String.init)
        switch (request.method, parts) {
        case ("GET", ["v1", "health"]):
            return HTTPResponse(status: 200, json: ["ok": true, "apiVersion": Self.version])
        case ("POST", ["v1", "plugins", "register"]):
            return register(request.body)
        case ("POST", ["v1", "activities"]):
            return upsertActivity(request.body)
        case ("DELETE", let p) where p.count == 4 && p[0] == "v1" && p[1] == "activities":
            return deleteActivity(plugin: p[2], id: p[3])
        case ("POST", ["v1", "notifications"]):
            return postNotification(request.body)
        case (_, let p) where p.first == "v1":
            return .error(p.count > 1 ? 405 : 404, "unknown route or method")
        default:
            return .error(404, "not found")
        }
    }

    // MARK: Routes

    private struct RegisterBody: Decodable { var id: String; var name: String; var version: String; var permissions: [PluginPermission] }

    private func register(_ body: Data) -> HTTPResponse {
        guard let b = try? JSONDecoder().decode(RegisterBody.self, from: body) else { return .error(400, "invalid JSON") }
        do {
            try plugins.register(PluginManifest(id: b.id, name: b.name, version: b.version, permissions: Set(b.permissions)))
            return HTTPResponse(status: 200, json: ["registered": b.id])
        } catch { return Self.respond(to: error) }
    }

    private struct ActivityBody: Decodable {
        var plugin: String; var id: String; var title: String
        var subtitle: String?; var icon: String?; var progress: Double?
        var priority: String?; var state: String?; var expiresInSeconds: Double?
    }

    private func upsertActivity(_ body: Data) -> HTTPResponse {
        guard let b = try? JSONDecoder().decode(ActivityBody.self, from: body) else { return .error(400, "invalid JSON") }
        do { try plugins.authorize(plugin: b.plugin, for: .activities) } catch { return Self.respond(to: error) }
        guard Self.isValidLocalID(b.id) else { return .error(400, "invalid id") }
        guard let title = Self.clean(b.title, max: 120) else { return .error(400, "title must be 1-120 characters") }
        if let s = b.subtitle, s.count > 200 { return .error(400, "subtitle too long") }
        if let icon = b.icon, icon.range(of: #"^[A-Za-z0-9._]{1,60}$"#, options: .regularExpression) == nil { return .error(400, "invalid icon") }
        if let p = b.progress, !(0...1).contains(p) { return .error(400, "progress must be between 0 and 1") }
        if let e = b.expiresInSeconds, !(1...86_400).contains(e) { return .error(400, "expiresInSeconds must be 1-86400") }

        let priority: ActivityPriority
        switch b.priority ?? "normal" {
        case "low": priority = .low
        case "normal": priority = .normal
        case "high": priority = .high
        default: return .error(400, "priority must be low, normal or high")
        }
        let state: ActivityState
        switch b.state ?? "active" {
        case "active": state = .active
        case "paused": state = .paused
        case "completed": state = .completed
        case "failed": state = .failed
        default: return .error(400, "invalid state")
        }

        let fullID = Self.fullID(plugin: b.plugin, id: b.id)
        let prefix = Self.prefix(plugin: b.plugin)
        let owned = activities.activities.filter { $0.id.hasPrefix(prefix) }
        if owned.count >= Self.maxActivitiesPerPlugin, !owned.contains(where: { $0.id == fullID }) {
            return .error(429, "too many activities for this plugin")
        }
        activities.upsert(Activity(
            id: fullID, title: title, subtitle: b.subtitle, iconSystemName: b.icon ?? "puzzlepiece.extension",
            progress: b.progress, priority: priority,
            expiresAt: b.expiresInSeconds.map { now().addingTimeInterval($0) }, state: state))
        return HTTPResponse(status: 200, json: ["id": fullID])
    }

    private func deleteActivity(plugin: String, id: String) -> HTTPResponse {
        do { try plugins.authorize(plugin: plugin, for: .activities) } catch { return Self.respond(to: error) }
        guard Self.isValidLocalID(id) else { return .error(400, "invalid id") }
        return activities.end(id: Self.fullID(plugin: plugin, id: id))
            ? HTTPResponse(status: 200, json: ["deleted": true]) : .error(404, "no such activity")
    }

    private struct NoticeBody: Decodable { var plugin: String; var title: String; var subtitle: String?; var icon: String?; var level: Double? }

    private func postNotification(_ body: Data) -> HTTPResponse {
        guard let b = try? JSONDecoder().decode(NoticeBody.self, from: body) else { return .error(400, "invalid JSON") }
        do { try plugins.authorize(plugin: b.plugin, for: .notifications) } catch { return Self.respond(to: error) }
        guard let title = Self.clean(b.title, max: 120) else { return .error(400, "title must be 1-120 characters") }
        if let s = b.subtitle, s.count > 200 { return .error(400, "subtitle too long") }
        if let icon = b.icon, icon.range(of: #"^[A-Za-z0-9._]{1,60}$"#, options: .regularExpression) == nil { return .error(400, "invalid icon") }
        notify(IslandNotice(title: title, subtitle: b.subtitle, systemImage: b.icon ?? "bell.fill", level: b.level))
        return HTTPResponse(status: 200, json: ["shown": true])
    }

    // MARK: Helpers

    static func prefix(plugin: String) -> String { "plugin.\(plugin)." }
    static func fullID(plugin: String, id: String) -> String { prefix(plugin: plugin) + id }
    static func isValidLocalID(_ id: String) -> Bool { id.range(of: #"^[A-Za-z0-9._\-]{1,64}$"#, options: .regularExpression) != nil }

    static func clean(_ s: String, max: Int) -> String? {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty || t.count > max ? nil : t
    }

    static func isLoopbackHost(_ host: String) -> Bool {
        let h = host.lowercased()
        let name = h.hasPrefix("[") ? String(h.prefix(while: { $0 != "]" }) + "]") : String(h.split(separator: ":", maxSplits: 1).first ?? "")
        return ["127.0.0.1", "localhost", "[::1]"].contains(name)
    }

    static func constantTimeEquals(_ a: String, _ b: String) -> Bool {
        let x = Array(a.utf8), y = Array(b.utf8)
        var diff = x.count ^ y.count
        for i in 0..<max(x.count, y.count) { diff |= Int(i < x.count ? x[i] : 0) ^ Int(i < y.count ? y[i] : 0) }
        return diff == 0
    }

    private static func respond(to error: Error) -> HTTPResponse {
        switch error as? PluginError {
        case .notRegistered: .error(403, "plugin is not registered")
        case .permissionDenied(let p): .error(403, "plugin lacks the '\(p.rawValue)' permission")
        case .invalidIdentifier: .error(400, "invalid plugin id")
        case .invalidName: .error(400, "invalid plugin name or version")
        case .tooManyPlugins: .error(429, "too many plugins")
        case nil: .error(400, "bad request")
        }
    }
}

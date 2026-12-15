import Foundation

/// One rate-limit window reported by Anthropic (for example the 5-hour or the weekly window).
public struct LimitWindow: Equatable, Sendable {
    /// Share of the window already used, 0...100, exactly as reported by the provider.
    public var utilization: Double
    public var resetsAt: Date?

    public init(utilization: Double, resetsAt: Date?) {
        self.utilization = utilization
        self.resetsAt = resetsAt
    }

    public var fraction: Double { min(max(utilization / 100, 0), 1) }
}

/// Provider-reported usage limits of the signed-in Claude account.
public struct ClaudeLimits: Equatable, Sendable {
    public var fiveHour: LimitWindow?
    public var weekly: LimitWindow?
    public var weeklyOpus: LimitWindow?
    public var weeklySonnet: LimitWindow?
    public var plan: String?
    public var fetchedAt: Date

    public init(fiveHour: LimitWindow? = nil, weekly: LimitWindow? = nil, weeklyOpus: LimitWindow? = nil,
                weeklySonnet: LimitWindow? = nil, plan: String? = nil, fetchedAt: Date = Date()) {
        self.fiveHour = fiveHour; self.weekly = weekly; self.weeklyOpus = weeklyOpus
        self.weeklySonnet = weeklySonnet; self.plan = plan; self.fetchedAt = fetchedAt
    }

    public var isEmpty: Bool { fiveHour == nil && weekly == nil && weeklyOpus == nil && weeklySonnet == nil }
}

/// Parses the credentials Claude Code stores in the macOS Keychain and the usage response.
/// Neither format is a documented public contract, so every field is optional and unknown fields are ignored.
public enum ClaudeLimitsParser {
    public struct Credentials: Equatable, Sendable {
        public var accessToken: String
        public var expiresAt: Date?
        public var plan: String?
        public init(accessToken: String, expiresAt: Date? = nil, plan: String? = nil) {
            self.accessToken = accessToken; self.expiresAt = expiresAt; self.plan = plan
        }
    }

    /// `{"claudeAiOauth": {"accessToken": …, "expiresAt": <ms since epoch>, "subscriptionType": …}}`
    public static func credentials(from data: Data) -> Credentials? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let oauth = root["claudeAiOauth"] as? [String: Any],
              let token = oauth["accessToken"] as? String, !token.isEmpty else { return nil }
        var expires: Date?
        if let ms = (oauth["expiresAt"] as? NSNumber)?.doubleValue { expires = Date(timeIntervalSince1970: ms / 1000) }
        return Credentials(accessToken: token, expiresAt: expires, plan: oauth["subscriptionType"] as? String)
    }

    public static func limits(from data: Data, plan: String? = nil, now: Date = Date()) -> ClaudeLimits? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        let limits = ClaudeLimits(
            fiveHour: window(root["five_hour"]), weekly: window(root["seven_day"]),
            weeklyOpus: window(root["seven_day_opus"]), weeklySonnet: window(root["seven_day_sonnet"]),
            plan: plan, fetchedAt: now)
        return limits.isEmpty ? nil : limits
    }

    private static func window(_ any: Any?) -> LimitWindow? {
        guard let dict = any as? [String: Any], let used = (dict["utilization"] as? NSNumber)?.doubleValue else { return nil }
        var reset: Date?
        if let s = dict["resets_at"] as? String { reset = parseDate(s) }
        return LimitWindow(utilization: used, resetsAt: reset)
    }

    private static func parseDate(_ s: String) -> Date? {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = f.date(from: s) { return d }
        f.formatOptions = [.withInternetDateTime]
        if let d = f.date(from: s) { return d }
        // Microsecond fractions (6 digits) are not accepted by ISO8601DateFormatter: trim to milliseconds.
        if let dot = s.firstIndex(of: "."), let tz = s[dot...].firstIndex(where: { $0 == "+" || $0 == "-" || $0 == "Z" }) {
            let digits = s[s.index(after: dot)..<tz]
            let trimmed = String(s[..<dot]) + "." + String(digits.prefix(3)) + String(s[tz...])
            f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            return f.date(from: trimmed)
        }
        return nil
    }
}

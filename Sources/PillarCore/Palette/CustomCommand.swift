import Foundation

/// A user-defined palette command that opens a URL, file or app. Shell execution is intentionally unsupported.
public struct CustomCommand: Codable, Equatable, Identifiable, Sendable {
    public var id: String { title }
    public var title: String
    /// `http(s)://`, `mailto:`, `file://` URL, or an absolute path.
    public var target: String
    public var keywords: [String]?

    public init(title: String, target: String, keywords: [String]? = nil) {
        self.title = title; self.target = target; self.keywords = keywords
    }

    public static let allowedSchemes: Set<String> = ["http", "https", "mailto", "file"]

    /// The URL to open, or `nil` when the target is unsafe or malformed.
    public var resolvedURL: URL? {
        if target.hasPrefix("/") { return URL(fileURLWithPath: target) }
        guard let url = URL(string: target), let scheme = url.scheme?.lowercased(),
              Self.allowedSchemes.contains(scheme) else { return nil }
        return url
    }

    /// Decodes a JSON array, silently dropping invalid entries.
    public static func parse(_ data: Data) -> [CustomCommand] {
        guard let all = try? JSONDecoder().decode([CustomCommand].self, from: data) else { return [] }
        return all.filter { !$0.title.trimmingCharacters(in: .whitespaces).isEmpty && $0.resolvedURL != nil }
    }
}

import Foundation

public struct SearchEngine: Codable, Equatable, Identifiable, Sendable {
    public var id: String { keyword }
    public var name: String
    /// Short prefix typed in the palette ("g swift").
    public var keyword: String
    /// URL with a `%s` placeholder for the percent-encoded query.
    public var template: String

    public init(name: String, keyword: String, template: String) {
        self.name = name; self.keyword = keyword; self.template = template
    }

    public func url(for query: String) -> URL? {
        guard template.contains("%s"), let scheme = URL(string: template)?.scheme ?? template.split(separator: ":").first.map(String.init),
              ["http", "https"].contains(scheme.lowercased()) else { return nil }
        var allowed = CharacterSet.urlQueryAllowed
        allowed.remove(charactersIn: "&+=#?/")
        guard let encoded = query.addingPercentEncoding(withAllowedCharacters: allowed) else { return nil }
        return URL(string: template.replacingOccurrences(of: "%s", with: encoded))
    }

    public static let defaults: [SearchEngine] = [
        SearchEngine(name: "Google", keyword: "g", template: "https://www.google.com/search?q=%s"),
        SearchEngine(name: "DuckDuckGo", keyword: "ddg", template: "https://duckduckgo.com/?q=%s"),
        SearchEngine(name: "Wikipedia", keyword: "w", template: "https://en.wikipedia.org/w/index.php?search=%s"),
        SearchEngine(name: "GitHub", keyword: "gh", template: "https://github.com/search?q=%s"),
        SearchEngine(name: "YouTube", keyword: "yt", template: "https://www.youtube.com/results?search_query=%s"),
        SearchEngine(name: "Apple Developer", keyword: "dev", template: "https://developer.apple.com/search/?q=%s"),
    ]

    /// Splits "g swift concurrency" into (engine, "swift concurrency").
    public static func parse(_ input: String, engines: [SearchEngine]) -> (engine: SearchEngine, query: String)? {
        let parts = input.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true)
        guard parts.count == 2, let engine = engines.first(where: { $0.keyword.lowercased() == parts[0].lowercased() }) else { return nil }
        let q = parts[1].trimmingCharacters(in: .whitespaces)
        return q.isEmpty ? nil : (engine, q)
    }
}

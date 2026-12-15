import Foundation

public struct PaletteResult: Identifiable {
    public let id: String
    public var title: String
    public var subtitle: String?
    public var systemImage: String
    public var score: Int
    /// Optional file whose Finder icon should be shown instead of the SF Symbol (e.g. an application).
    public var iconFilePath: String?
    public var action: @MainActor () -> Void

    public init(id: String, title: String, subtitle: String? = nil, systemImage: String, score: Int,
                iconFilePath: String? = nil, action: @escaping @MainActor () -> Void) {
        self.iconFilePath = iconFilePath
        self.id = id; self.title = title; self.subtitle = subtitle
        self.systemImage = systemImage; self.score = score; self.action = action
    }
}

/// A source of palette results (commands, apps, clipboard, calculator, ...).
@MainActor
public protocol PaletteProvider: AnyObject {
    func results(for query: String) -> [PaletteResult]
}

/// A static, searchable command.
public struct PaletteCommand {
    public var id: String
    public var title: String
    public var subtitle: String?
    public var systemImage: String
    public var keywords: [String]
    public var action: @MainActor () -> Void

    public init(id: String, title: String, subtitle: String? = nil, systemImage: String,
                keywords: [String] = [], action: @escaping @MainActor () -> Void) {
        self.id = id; self.title = title; self.subtitle = subtitle
        self.systemImage = systemImage; self.keywords = keywords; self.action = action
    }
}

@MainActor
public final class CommandsProvider: PaletteProvider {
    public var commands: [PaletteCommand] = []
    public init() {}

    public func results(for query: String) -> [PaletteResult] {
        commands.compactMap { c in
            let best = ([c.title] + c.keywords).compactMap { FuzzyMatcher.score(query: query, candidate: $0) }.max()
            return best.map { PaletteResult(id: c.id, title: c.title, subtitle: c.subtitle,
                                            systemImage: c.systemImage, score: $0 + 5, action: c.action) }
        }
    }
}

@MainActor
public final class CalculatorProvider: PaletteProvider {
    private let copy: @MainActor (String) -> Void
    public init(copy: @escaping @MainActor (String) -> Void) { self.copy = copy }

    public func results(for query: String) -> [PaletteResult] {
        guard Calculator.looksLikeExpression(query), let value = Calculator.evaluate(query) else { return [] }
        let text = Calculator.format(value)
        return [PaletteResult(id: "calc", title: "= \(text)", subtitle: "Press return to copy the result",
                              systemImage: "equal.circle.fill", score: 10_000) { [copy] in copy(text) }]
    }
}

@MainActor
public final class WebSearchProvider: PaletteProvider {
    public var engines: [SearchEngine]
    private let open: @MainActor (URL) -> Void
    public init(engines: [SearchEngine] = SearchEngine.defaults, open: @escaping @MainActor (URL) -> Void) {
        self.engines = engines; self.open = open
    }

    public func results(for query: String) -> [PaletteResult] {
        guard let (engine, q) = SearchEngine.parse(query, engines: engines), let url = engine.url(for: q) else { return [] }
        return [PaletteResult(id: "search.\(engine.keyword)", title: "Search \(engine.name) for “\(q)”",
                              subtitle: url.host, systemImage: "magnifyingglass", score: 9_000) { [open] in open(url) }]
    }
}

/// Merges provider results, best first. An empty query yields each provider's default listing.
@MainActor
public final class PaletteEngine {
    public var providers: [PaletteProvider] = []
    public init() {}

    public func search(_ query: String, limit: Int = 30) -> [PaletteResult] {
        let q = query.trimmingCharacters(in: .whitespaces)
        var seen = Set<String>()
        return providers.flatMap { $0.results(for: q) }
            .sorted { $0.score > $1.score }
            .filter { seen.insert($0.id).inserted }
            .prefix(limit).map { $0 }
    }
}

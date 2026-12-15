import Foundation
import Observation

public enum ClipboardKind: String, Codable, Sendable, CaseIterable {
    case text, url, email, color, image, file
}

public struct ClipboardItem: Identifiable, Equatable, Codable, Sendable {
    public let id: UUID
    public var kind: ClipboardKind
    /// Text content, URL string, color string, or file path. For images, a short description.
    public var text: String
    /// PNG data for images (kept small by the caller).
    public var imageData: Data?
    public var sourceApp: String?
    public var copiedAt: Date
    public var isPinned: Bool
    public var isFavorite: Bool
    /// Text found in an image by on-device OCR (searchable); `nil` when none was found.
    public var recognizedText: String?

    public init(id: UUID = UUID(), kind: ClipboardKind, text: String, imageData: Data? = nil,
                sourceApp: String? = nil, copiedAt: Date = Date(), isPinned: Bool = false, isFavorite: Bool = false,
                recognizedText: String? = nil) {
        self.recognizedText = recognizedText
        self.id = id; self.kind = kind; self.text = text; self.imageData = imageData
        self.sourceApp = sourceApp; self.copiedAt = copiedAt; self.isPinned = isPinned; self.isFavorite = isFavorite
    }
}

/// Classifies copied text so the UI can offer smart actions.
public enum ClipboardClassifier {
    public static func kind(forText raw: String) -> ClipboardKind {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty, !s.contains("\n") else { return .text }
        if let url = URL(string: s), let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme),
           let host = url.host, host.contains(".") || host == "localhost" { return .url }
        if s.range(of: #"^[A-Z0-9a-z._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}$"#, options: .regularExpression) != nil { return .email }
        if s.range(of: #"^#(?:[0-9a-fA-F]{3}|[0-9a-fA-F]{6}|[0-9a-fA-F]{8})$"#, options: .regularExpression) != nil { return .color }
        if s.range(of: #"^(?:rgb|hsl)a?\(\s*[\d.%\s,/]+\)$"#, options: .regularExpression) != nil { return .color }
        return .text
    }
}

/// In-memory clipboard history with pinning, favorites, search, limits and persistence hooks.
@MainActor
@Observable
public final class ClipboardStore {
    public private(set) var items: [ClipboardItem]
    public var limit: Int { didSet { trim() } }
    @ObservationIgnored public var onChange: (([ClipboardItem]) -> Void)?

    public init(items: [ClipboardItem] = [], limit: Int = 200) {
        self.items = items
        self.limit = max(limit, 1)
    }

    /// Adds an item at the top. A duplicate (same kind and content) is moved to the top, keeping its flags.
    @discardableResult
    public func add(_ item: ClipboardItem) -> ClipboardItem {
        var item = item
        if let i = items.firstIndex(where: { $0.kind == item.kind && $0.text == item.text && $0.imageData == item.imageData }) {
            let old = items.remove(at: i)
            item.isPinned = old.isPinned
            item.isFavorite = old.isFavorite
        }
        items.insert(item, at: 0)
        trim()
        changed()
        return item
    }

    public func remove(id: UUID) {
        items.removeAll { $0.id == id }
        changed()
    }

    public func setRecognizedText(id: UUID, _ text: String?) { mutate(id) { $0.recognizedText = text } }
    public func togglePinned(id: UUID) { mutate(id) { $0.isPinned.toggle() } }
    public func toggleFavorite(id: UUID) { mutate(id) { $0.isFavorite.toggle() } }

    /// Removes everything except pinned items (unless `includingPinned`).
    public func clear(includingPinned: Bool = false) {
        items.removeAll { includingPinned || !$0.isPinned }
        changed()
    }

    /// Pinned first, then most recent. Optional kind filter and case-insensitive substring search.
    public func results(matching query: String = "", kind: ClipboardKind? = nil, favoritesOnly: Bool = false) -> [ClipboardItem] {
        let q = query.trimmingCharacters(in: .whitespaces)
        let filtered = items.filter { item in
            (kind == nil || item.kind == kind) && (!favoritesOnly || item.isFavorite)
                && (q.isEmpty || item.text.localizedCaseInsensitiveContains(q) || (item.sourceApp?.localizedCaseInsensitiveContains(q) ?? false)
                        || (item.recognizedText?.localizedCaseInsensitiveContains(q) ?? false))
        }
        return filtered.sorted { a, b in
            if a.isPinned != b.isPinned { return a.isPinned }
            return a.copiedAt > b.copiedAt
        }
    }

    private func mutate(_ id: UUID, _ f: (inout ClipboardItem) -> Void) {
        guard let i = items.firstIndex(where: { $0.id == id }) else { return }
        f(&items[i])
        changed()
    }

    /// Drops the oldest unpinned, non-favorite items beyond the limit.
    private func trim() {
        var overflow = items.count - limit
        guard overflow > 0 else { return }
        for i in items.indices.reversed() where overflow > 0 && !items[i].isPinned && !items[i].isFavorite {
            items.remove(at: i)
            overflow -= 1
        }
    }

    private func changed() { onChange?(items) }
}

/// Decides whether a copy should be recorded at all.
public struct ClipboardPrivacyPolicy: Equatable, Sendable {
    /// Bundle identifiers whose copies are never recorded.
    public var excludedBundleIDs: Set<String>
    /// Pasteboard type identifiers that mark sensitive/transient content (de-facto standard of password managers).
    public static let concealedTypes: Set<String> = [
        "org.nspasteboard.ConcealedType", "org.nspasteboard.TransientType", "org.nspasteboard.AutoGeneratedType",
        "com.agilebits.onepassword", "de.petermaurer.TransientPasteboardType",
    ]
    public static let defaultExcludedApps: Set<String> = [
        "com.1password.1password", "com.agilebits.onepassword7", "com.agilebits.onepassword-osx",
        "com.apple.keychainaccess", "com.apple.Passwords", "com.bitwarden.desktop", "org.keepassxc.keepassxc",
        "com.lastpass.LastPass", "com.dashlane.dashlanephonefinal", "in.sinew.Enpass-Desktop",
    ]

    public init(excludedBundleIDs: Set<String> = ClipboardPrivacyPolicy.defaultExcludedApps) {
        self.excludedBundleIDs = excludedBundleIDs
    }

    public func shouldRecord(frontmostBundleID: String?, pasteboardTypes: [String]) -> Bool {
        if let id = frontmostBundleID, excludedBundleIDs.contains(id) { return false }
        return Self.concealedTypes.isDisjoint(with: pasteboardTypes)
    }
}

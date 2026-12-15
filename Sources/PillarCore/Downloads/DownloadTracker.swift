import Foundation

public enum DownloadEvent: Equatable, Sendable {
    case started(name: String)
    case completed(name: String)
    case cancelled(name: String)
}

/// Detects browser downloads from directory listings only.
///
/// Limitation: browsers do not publish total sizes, so Pillar reports *start* and *completion*, never a
/// percentage. Detection relies on the partial-file suffixes below (Chrome/Edge/Brave/Arc, Safari, Firefox).
public struct DownloadTracker: Sendable {
    public static let partialSuffixes = ["crdownload", "download", "part", "partial", "opdownload"]

    private var active: Set<String> = []

    public init() {}

    public static func baseName(ofPartial file: String) -> String? {
        let ns = file as NSString
        guard partialSuffixes.contains(ns.pathExtension.lowercased()) else { return nil }
        let base = ns.deletingPathExtension
        return base.isEmpty || base.hasPrefix(".") ? nil : base
    }

    public var activeDownloads: Set<String> { active }

    public mutating func ingest(_ names: Set<String>) -> [DownloadEvent] {
        let partials = Set(names.compactMap(Self.baseName(ofPartial:)))
        var events: [DownloadEvent] = []
        for base in partials.subtracting(active).sorted() { events.append(.started(name: base)) }
        for base in active.subtracting(partials).sorted() {
            events.append(names.contains(base) ? .completed(name: base) : .cancelled(name: base))
        }
        active = partials
        return events
    }
}

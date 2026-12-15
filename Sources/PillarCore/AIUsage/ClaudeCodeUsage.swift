import Foundation

public struct TokenUsage: Equatable, Sendable {
    public var input = 0, output = 0, cacheCreation = 0, cacheRead = 0
    public init(input: Int = 0, output: Int = 0, cacheCreation: Int = 0, cacheRead: Int = 0) {
        self.input = input; self.output = output; self.cacheCreation = cacheCreation; self.cacheRead = cacheRead
    }
    public var total: Int { input + output + cacheCreation + cacheRead }
    public static func + (a: Self, b: Self) -> Self {
        Self(input: a.input + b.input, output: a.output + b.output,
             cacheCreation: a.cacheCreation + b.cacheCreation, cacheRead: a.cacheRead + b.cacheRead)
    }
}

public struct UsageRecord: Equatable, Sendable {
    public var date: Date
    public var model: String?
    public var usage: TokenUsage
    /// De-duplication key (message id + request id) when available.
    public var key: String?
}

/// Parses Claude Code's local JSONL transcripts (`~/.claude/projects/**/*.jsonl`).
/// Only token counts are read; prompts and responses are never inspected or stored.
/// The log format is not a public contract, so unknown lines are skipped rather than guessed at.
public enum ClaudeCodeLogParser {
    private static func date(from s: String) -> Date? {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = f.date(from: s) { return d }
        f.formatOptions = [.withInternetDateTime]
        return f.date(from: s)
    }

    public static func parse(line: Data) -> UsageRecord? {
        guard let obj = (try? JSONSerialization.jsonObject(with: line)) as? [String: Any],
              let ts = obj["timestamp"] as? String, let when = date(from: ts),
              let message = obj["message"] as? [String: Any],
              let usage = message["usage"] as? [String: Any] else { return nil }
        func n(_ k: String) -> Int { (usage[k] as? NSNumber)?.intValue ?? 0 }
        let tokens = TokenUsage(input: n("input_tokens"), output: n("output_tokens"),
                                cacheCreation: n("cache_creation_input_tokens"), cacheRead: n("cache_read_input_tokens"))
        guard tokens.total > 0 else { return nil }
        var key: String?
        if let id = message["id"] as? String, let req = obj["requestId"] as? String { key = id + ":" + req }
        return UsageRecord(date: when, model: message["model"] as? String, usage: tokens, key: key)
    }
}

public struct UsageSummary: Equatable, Sendable {
    public struct Day: Equatable, Sendable, Identifiable {
        public var id: Date { day }
        public var day: Date
        public var usage: TokenUsage
        public init(day: Date, usage: TokenUsage) { self.day = day; self.usage = usage }
    }
    public var today = TokenUsage()
    public var last7Days = TokenUsage()
    public var days: [Day] = []
    public var byModel: [String: TokenUsage] = [:]
    public var recordCount = 0
    /// The 5-hour usage window containing the latest activity, if it is still running.
    public var block: SessionBlock?

    public init(today: TokenUsage = TokenUsage(), last7Days: TokenUsage = TokenUsage(), days: [Day] = [],
                byModel: [String: TokenUsage] = [:], recordCount: Int = 0, block: SessionBlock? = nil) {
        self.today = today; self.last7Days = last7Days; self.days = days
        self.byModel = byModel; self.recordCount = recordCount; self.block = block
    }
}

/// An estimated 5-hour usage window, reconstructed from local logs (start rounded down to the hour).
/// Anthropic does not publish how windows are computed, so callers must label this an estimate.
public struct SessionBlock: Equatable, Sendable {
    public static let length: TimeInterval = 5 * 3600
    public var start: Date
    public var usage: TokenUsage
    public init(start: Date, usage: TokenUsage) { self.start = start; self.usage = usage }
    public var end: Date { start.addingTimeInterval(Self.length) }
}

public enum UsageAggregator {
    /// Deduplicates by key, then totals today, the last 7 days (including today) and per-day / per-model.
    public static func summarize(_ records: [UsageRecord], now: Date = Date(), calendar: Calendar = .current) -> UsageSummary {
        var seen = Set<String>()
        var summary = UsageSummary()
        let today = calendar.startOfDay(for: now)
        let weekStart = calendar.date(byAdding: .day, value: -6, to: today)!
        var perDay: [Date: TokenUsage] = [:]
        var unique: [UsageRecord] = []
        for r in records {
            if let k = r.key, !seen.insert(k).inserted { continue }
            summary.recordCount += 1
            unique.append(r)
            let day = calendar.startOfDay(for: r.date)
            guard day >= weekStart, day <= today else { continue }
            perDay[day, default: TokenUsage()] = perDay[day, default: TokenUsage()] + r.usage
            summary.last7Days = summary.last7Days + r.usage
            if day == today { summary.today = summary.today + r.usage }
            if let m = r.model { summary.byModel[m, default: TokenUsage()] = summary.byModel[m, default: TokenUsage()] + r.usage }
        }
        summary.days = (0..<7).map { offset in
            let d = calendar.date(byAdding: .day, value: -6 + offset, to: today)!
            return .init(day: d, usage: perDay[d] ?? TokenUsage())
        }
        summary.block = currentBlock(unique, now: now, calendar: calendar)
        return summary
    }
}

extension UsageAggregator {
    /// Groups records into 5-hour windows (a new window starts at the first record after the previous one
    /// ended) and returns the one that is still open at `now`.
    public static func currentBlock(_ records: [UsageRecord], now: Date = Date(), calendar: Calendar = .current) -> SessionBlock? {
        var current: SessionBlock?
        for r in records.sorted(by: { $0.date < $1.date }) {
            if let c = current, r.date < c.end {
                current?.usage = c.usage + r.usage
            } else {
                let hour = calendar.dateInterval(of: .hour, for: r.date)?.start ?? r.date
                current = SessionBlock(start: hour, usage: r.usage)
            }
        }
        guard let block = current, now < block.end else { return nil }
        return block
    }
}

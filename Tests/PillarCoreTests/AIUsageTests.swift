import XCTest
@testable import PillarCore

final class AIUsageTests: XCTestCase {
    // Synthetic fixtures shaped like Claude Code transcript lines.
    private func line(_ ts: String, id: String = "m1", req: String = "r1", input: Int = 10, output: Int = 20,
                      cacheW: Int = 0, cacheR: Int = 0, model: String = "model-x") -> Data {
        Data("""
        {"timestamp":"\(ts)","requestId":"\(req)","message":{"id":"\(id)","model":"\(model)","usage":{"input_tokens":\(input),"output_tokens":\(output),"cache_creation_input_tokens":\(cacheW),"cache_read_input_tokens":\(cacheR)}}}
        """.utf8)
    }

    func testParsesUsageLine() throws {
        let r = try XCTUnwrap(ClaudeCodeLogParser.parse(line: line("2026-12-15T09:00:00.123Z", cacheW: 5, cacheR: 7)))
        XCTAssertEqual(r.usage, TokenUsage(input: 10, output: 20, cacheCreation: 5, cacheRead: 7))
        XCTAssertEqual(r.usage.total, 42); XCTAssertEqual(r.key, "m1:r1"); XCTAssertEqual(r.model, "model-x")
    }

    func testSkipsLinesWithoutUsageOrGarbage() {
        XCTAssertNil(ClaudeCodeLogParser.parse(line: Data("not json".utf8)))
        XCTAssertNil(ClaudeCodeLogParser.parse(line: Data(#"{"timestamp":"2026-12-15T09:00:00Z","message":{"content":"hi"}}"#.utf8)))
        XCTAssertNil(ClaudeCodeLogParser.parse(line: line("2026-12-15T09:00:00Z", input: 0, output: 0)))
        XCTAssertNil(ClaudeCodeLogParser.parse(line: Data(#"{"timestamp":"bad","message":{"usage":{"input_tokens":1}}}"#.utf8)))
    }

    func testAggregationDedupesAndWindows() {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "UTC")!
        let now = ISO8601DateFormatter().date(from: "2026-12-15T12:00:00Z")!
        let recs = [
            line("2026-12-15T09:00:00Z"), line("2026-12-15T09:00:01Z"),            // same key twice → counted once
            line("2026-12-15T10:00:00Z", id: "m2"),
            line("2026-12-10T10:00:00Z", id: "m3"),                                  // within 7 days
            line("2026-12-01T10:00:00Z", id: "m4"),                                  // too old for the window
        ].compactMap { ClaudeCodeLogParser.parse(line: $0) }
        let s = UsageAggregator.summarize(recs, now: now, calendar: cal)
        XCTAssertEqual(s.today.total, 60)
        XCTAssertEqual(s.last7Days.total, 90)
        XCTAssertEqual(s.days.count, 7)
        XCTAssertEqual(s.days.last?.usage.total, 60)
        XCTAssertEqual(s.byModel["model-x"]?.total, 90)
    }
}

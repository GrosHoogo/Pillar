import XCTest
@testable import PillarCore

final class ClaudeLimitsTests: XCTestCase {
    func testParsesUsageResponse() throws {
        let json = """
        {"five_hour":{"utilization":37.5,"resets_at":"2026-12-15T18:00:00.123456+00:00"},
         "seven_day":{"utilization":12,"resets_at":"2026-12-19T09:00:00+00:00"},
         "seven_day_opus":null,"extra_usage":{"is_enabled":false}}
        """.data(using: .utf8)!
        let limits = try XCTUnwrap(ClaudeLimitsParser.limits(from: json, plan: "max"))
        XCTAssertEqual(limits.fiveHour?.utilization, 37.5)
        XCTAssertEqual(limits.fiveHour?.fraction ?? 0, 0.375, accuracy: 0.0001)
        XCTAssertEqual(limits.weekly?.utilization, 12)
        XCTAssertNil(limits.weeklyOpus)
        XCTAssertEqual(limits.plan, "max")
        XCTAssertNotNil(limits.fiveHour?.resetsAt, "microsecond fractions must still parse")
        XCTAssertNotNil(limits.weekly?.resetsAt)
    }

    func testEmptyOrMalformedResponsesGiveNil() {
        XCTAssertNil(ClaudeLimitsParser.limits(from: Data("{}".utf8)))
        XCTAssertNil(ClaudeLimitsParser.limits(from: Data("not json".utf8)))
        XCTAssertNil(ClaudeLimitsParser.limits(from: Data(#"{"five_hour":{"utilization":"x"}}"#.utf8)))
    }

    func testFractionIsClamped() {
        XCTAssertEqual(LimitWindow(utilization: 140, resetsAt: nil).fraction, 1)
        XCTAssertEqual(LimitWindow(utilization: -5, resetsAt: nil).fraction, 0)
    }

    func testParsesCredentialsWithoutKeepingExtraFields() throws {
        let json = #"{"claudeAiOauth":{"accessToken":"test-token","refreshToken":"x","expiresAt":1800000000000,"subscriptionType":"pro"}}"#
        let c = try XCTUnwrap(ClaudeLimitsParser.credentials(from: Data(json.utf8)))
        XCTAssertEqual(c.accessToken, "test-token")
        XCTAssertEqual(c.plan, "pro")
        XCTAssertEqual(c.expiresAt, Date(timeIntervalSince1970: 1_800_000_000))
        XCTAssertNil(ClaudeLimitsParser.credentials(from: Data("{}".utf8)))
        XCTAssertNil(ClaudeLimitsParser.credentials(from: Data(#"{"claudeAiOauth":{"accessToken":""}}"#.utf8)))
    }
}

import XCTest
@testable import PillarCore

final class WeatherTests: XCTestCase {
    private let json = """
    {"utc_offset_seconds":3600,"current":{"time":"2026-12-15T11:00","temperature_2m":11.2,"weather_code":3,"is_day":1},
     "hourly":{"time":["2026-12-15T10:00","2026-12-15T11:00","2026-12-15T12:00","2026-12-15T13:00","2026-12-15T14:00","2026-12-15T15:00"],
       "temperature_2m":[10,11,12,13,14,15],"weather_code":[3,3,61,61,0,0],"is_day":[1,1,1,1,1,1]},
     "daily":{"time":["2026-12-15","2026-12-16","2026-12-17","2026-12-18","2026-12-19"],"weather_code":[3,61,0,1,2],
       "temperature_2m_max":[12,13,9,8,10],"temperature_2m_min":[5,6,3,2,4]}}
    """

    func testParsesForecastAndSelectsUpcomingHours() throws {
        // 11:20 in UTC+1 == 10:20 UTC
        let now = ISO8601DateFormatter().date(from: "2026-12-15T10:20:00Z")!
        let f = try XCTUnwrap(OpenMeteo.parse(Data(json.utf8), now: now))
        XCTAssertEqual(f.temperature, 11.2, accuracy: 0.001)
        XCTAssertEqual(f.hours.count, 4)
        XCTAssertEqual(f.hours.first?.temperature, 11)   // the 11:00 hour is still "now"
        XCTAssertEqual(f.hours.last?.temperature, 14)
        XCTAssertEqual(f.days.count, 4)
        XCTAssertEqual(f.high, 12); XCTAssertEqual(f.low, 5)
    }

    func testRejectsMalformedPayloads() {
        XCTAssertNil(OpenMeteo.parse(Data("{}".utf8)))
        XCTAssertNil(OpenMeteo.parse(Data("not json".utf8)))
        let mismatched = json.replacingOccurrences(of: "\"temperature_2m\":[10,11,12,13,14,15]", with: "\"temperature_2m\":[10]")
        XCTAssertNil(OpenMeteo.parse(Data(mismatched.utf8)))
    }

    func testURLRoundsCoordinatesAndValidates() throws {
        let u = try XCTUnwrap(OpenMeteo.url(latitude: 48.853382, longitude: 2.355208, fahrenheit: false))
        XCTAssertTrue(u.absoluteString.contains("latitude=48.85"))
        XCTAssertFalse(u.absoluteString.contains("48.853"))
        XCTAssertTrue(u.absoluteString.contains("temperature_unit=celsius"))
        XCTAssertNil(OpenMeteo.url(latitude: 120, longitude: 0, fahrenheit: false))
    }

    func testCodeMapping() {
        XCTAssertEqual(WeatherCode.symbol(0, isDay: false), "moon.stars.fill")
        XCTAssertEqual(WeatherCode.symbol(63), "cloud.rain.fill")
        XCTAssertEqual(WeatherCode.description(95), "Thunderstorm")
    }
}

final class UsageBlockTests: XCTestCase {
    private func rec(_ iso: String, _ tokens: Int) -> UsageRecord {
        UsageRecord(date: ISO8601DateFormatter().date(from: iso)!, model: nil, usage: TokenUsage(output: tokens), key: nil)
    }

    func testGroupsRecordsIntoFiveHourWindows() {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "UTC")!
        let records = [rec("2026-12-15T01:10:00Z", 10), rec("2026-12-15T03:00:00Z", 20),   // window 01:00–06:00
                       rec("2026-12-15T07:30:00Z", 5), rec("2026-12-15T09:00:00Z", 7)]   // window 07:00–12:00
        let now = ISO8601DateFormatter().date(from: "2026-12-15T10:00:00Z")!
        let block = UsageAggregator.currentBlock(records, now: now, calendar: cal)
        XCTAssertEqual(block?.usage.total, 12)
        XCTAssertEqual(block?.start, ISO8601DateFormatter().date(from: "2026-12-15T07:00:00Z"))
    }

    func testNoBlockWhenWindowEnded() {
        let records = [rec("2026-12-15T01:10:00Z", 10)]
        let now = ISO8601DateFormatter().date(from: "2026-12-15T09:00:00Z")!
        XCTAssertNil(UsageAggregator.currentBlock(records, now: now))
    }
}

@MainActor
final class ClipboardOCRSearchTests: XCTestCase {
    func testSearchMatchesRecognizedImageText() {
        let store = ClipboardStore()
        let img = store.add(ClipboardItem(kind: .image, text: "Image 10×10", imageData: Data([1])))
        store.add(ClipboardItem(kind: .text, text: "unrelated"))
        XCTAssertTrue(store.results(matching: "invoice").isEmpty)
        store.setRecognizedText(id: img.id, "Invoice #42 total due")
        XCTAssertEqual(store.results(matching: "invoice").map(\.id), [img.id])
    }
}

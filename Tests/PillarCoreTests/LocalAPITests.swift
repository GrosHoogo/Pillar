import XCTest
@testable import PillarCore

final class HTTPParserTests: XCTestCase {
    private func parse(_ s: String) -> HTTPParseResult { HTTPParser.parse(Data(s.utf8)) }

    func testCompleteRequestWithBody() {
        guard case .complete(let r) = parse("POST /v1/x?y=1 HTTP/1.1\r\nHost: 127.0.0.1\r\nContent-Length: 2\r\n\r\n{}") else { return XCTFail() }
        XCTAssertEqual(r.method, "POST"); XCTAssertEqual(r.path, "/v1/x"); XCTAssertEqual(r.body, Data("{}".utf8))
        XCTAssertEqual(r.headers["host"], "127.0.0.1")
    }
    func testIncomplete() {
        XCTAssertEqual(parse("GET / HTTP/1.1\r\nHost: a"), .incomplete)
        XCTAssertEqual(parse("POST / HTTP/1.1\r\nContent-Length: 10\r\n\r\nabc"), .incomplete)
    }
    func testRejectsMalformedAndOversized() {
        XCTAssertEqual(parse("garbage\r\n\r\n"), .invalid(status: 400))
        XCTAssertEqual(parse("GET / HTTP/1.1\r\nBad Header\r\n\r\n"), .invalid(status: 400))
        XCTAssertEqual(parse("POST / HTTP/1.1\r\nContent-Length: 999999\r\n\r\n"), .invalid(status: 413))
        XCTAssertEqual(parse("POST / HTTP/1.1\r\nContent-Length: -1\r\n\r\n"), .invalid(status: 400))
        XCTAssertEqual(parse("POST / HTTP/1.1\r\nTransfer-Encoding: chunked\r\n\r\n"), .invalid(status: 501))
        XCTAssertEqual(HTTPParser.parse(Data(repeating: 65, count: 20_000)), .invalid(status: 431))
    }
}

final class RateLimiterTests: XCTestCase {
    func testBurstThenRefill() {
        var l = RateLimiter(capacity: 3, refillPerSecond: 1)
        let t = Date()
        XCTAssertTrue(l.allow(at: t)); XCTAssertTrue(l.allow(at: t)); XCTAssertTrue(l.allow(at: t))
        XCTAssertFalse(l.allow(at: t))
        XCTAssertTrue(l.allow(at: t.addingTimeInterval(1.1)))
    }
}

@MainActor
final class LocalAPIHandlerTests: XCTestCase {
    let token = "secret-token"
    var plugins: PluginRegistry!
    var activities: ActivityManager!
    var notices: [IslandNotice] = []
    var api: LocalAPIHandler!

    override func setUp() async throws {
        plugins = PluginRegistry(); activities = ActivityManager(); notices = []
        api = LocalAPIHandler(token: token, plugins: plugins, activities: activities, notify: { [unowned self] in self.notices.append($0) })
    }

    private func req(_ method: String, _ path: String, _ body: String = "", auth: String? = nil, host: String = "127.0.0.1:9999",
                     extra: [String: String] = [:]) -> HTTPRequest {
        var h = ["host": host, "authorization": auth ?? "Bearer \(token)"]
        h.merge(extra) { $1 }
        return HTTPRequest(method: method, path: path, headers: h, body: Data(body.utf8))
    }

    private func register(perms: String = "[\"activities\",\"notifications\"]") {
        _ = api.handle(req("POST", "/v1/plugins/register", "{\"id\":\"demo\",\"name\":\"Demo\",\"version\":\"1.0\",\"permissions\":\(perms)}"))
    }

    func testAuthRequired() {
        XCTAssertEqual(api.handle(req("GET", "/v1/health", auth: "Bearer nope")).status, 401)
        XCTAssertEqual(api.handle(req("GET", "/v1/health", auth: "")).status, 401)
        XCTAssertEqual(api.handle(req("GET", "/v1/health")).status, 200)
    }

    func testRejectsBrowserOriginAndForeignHost() {
        XCTAssertEqual(api.handle(req("GET", "/v1/health", extra: ["origin": "https://evil.example"])).status, 403)
        XCTAssertEqual(api.handle(req("GET", "/v1/health", host: "evil.example")).status, 403)
        XCTAssertEqual(api.handle(req("GET", "/v1/health", host: "localhost:9999")).status, 200)
    }

    func testActivityLifecycleAndNamespacing() {
        register()
        let r = api.handle(req("POST", "/v1/activities", "{\"plugin\":\"demo\",\"id\":\"job\",\"title\":\"Build\",\"progress\":0.5,\"expiresInSeconds\":60}"))
        XCTAssertEqual(r.status, 200)
        XCTAssertEqual(activities.activity(id: "plugin.demo.job")?.title, "Build")
        XCTAssertEqual(api.handle(req("DELETE", "/v1/activities/demo/job")).status, 200)
        XCTAssertEqual(api.handle(req("DELETE", "/v1/activities/demo/job")).status, 404)
    }

    func testPermissionsAndRegistrationEnforced() {
        XCTAssertEqual(api.handle(req("POST", "/v1/activities", "{\"plugin\":\"ghost\",\"id\":\"a\",\"title\":\"t\"}")).status, 403)
        register(perms: "[\"notifications\"]")
        XCTAssertEqual(api.handle(req("POST", "/v1/activities", "{\"plugin\":\"demo\",\"id\":\"a\",\"title\":\"t\"}")).status, 403)
        XCTAssertEqual(api.handle(req("POST", "/v1/notifications", "{\"plugin\":\"demo\",\"title\":\"Hi\"}")).status, 200)
        XCTAssertEqual(notices.first?.title, "Hi")
    }

    func testValidation() {
        register()
        func post(_ json: String) -> Int { api.handle(req("POST", "/v1/activities", json)).status }
        XCTAssertEqual(post("{\"plugin\":\"demo\",\"id\":\"a\",\"title\":\"\"}"), 400)
        XCTAssertEqual(post("{\"plugin\":\"demo\",\"id\":\"../x\",\"title\":\"t\"}"), 400)
        XCTAssertEqual(post("{\"plugin\":\"demo\",\"id\":\"a\",\"title\":\"t\",\"progress\":2}"), 400)
        XCTAssertEqual(post("{\"plugin\":\"demo\",\"id\":\"a\",\"title\":\"t\",\"priority\":\"critical\"}"), 400)
        XCTAssertEqual(post("{\"plugin\":\"demo\",\"id\":\"a\",\"title\":\"t\",\"icon\":\"a b\"}"), 400)
        XCTAssertEqual(post("not json"), 400)
    }

    func testPerPluginActivityCap() {
        register()
        for i in 0..<LocalAPIHandler.maxActivitiesPerPlugin {
            XCTAssertEqual(api.handle(req("POST", "/v1/activities", "{\"plugin\":\"demo\",\"id\":\"a\(i)\",\"title\":\"t\"}")).status, 200)
        }
        XCTAssertEqual(api.handle(req("POST", "/v1/activities", "{\"plugin\":\"demo\",\"id\":\"extra\",\"title\":\"t\"}")).status, 429)
        XCTAssertEqual(api.handle(req("POST", "/v1/activities", "{\"plugin\":\"demo\",\"id\":\"a0\",\"title\":\"update\"}")).status, 200)
    }

    func testRateLimit() {
        var last = 200
        for _ in 0..<60 { last = api.handle(req("GET", "/v1/health")).status }
        XCTAssertEqual(last, 429)
    }

    func testUnknownRoutes() {
        XCTAssertEqual(api.handle(req("GET", "/nope")).status, 404)
        XCTAssertEqual(api.handle(req("PUT", "/v1/health")).status, 405)
    }

    func testPluginIDValidation() {
        XCTAssertTrue(PluginRegistry.isValidID("my-plugin.v2"))
        XCTAssertFalse(PluginRegistry.isValidID("Bad ID"))
        XCTAssertFalse(PluginRegistry.isValidID(""))
        XCTAssertTrue(LocalAPIHandler.constantTimeEquals("abc", "abc"))
        XCTAssertFalse(LocalAPIHandler.constantTimeEquals("abc", "abd"))
        XCTAssertFalse(LocalAPIHandler.constantTimeEquals("abc", "abcd"))
    }
}

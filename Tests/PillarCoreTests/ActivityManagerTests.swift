import XCTest
@testable import PillarCore

@MainActor
final class ActivityManagerTests: XCTestCase {
    func testOrdersByPriorityThenCreation() {
        let m = ActivityManager()
        let t = Date()
        m.upsert(Activity(id: "a", title: "A", priority: .normal, createdAt: t))
        m.upsert(Activity(id: "b", title: "B", priority: .high, createdAt: t.addingTimeInterval(1)))
        m.upsert(Activity(id: "c", title: "C", priority: .normal, createdAt: t.addingTimeInterval(-1)))
        XCTAssertEqual(m.activities.map(\.id), ["b", "c", "a"])
    }

    func testUpsertReplacesAndKeepsCreationDate() {
        let m = ActivityManager()
        let t = Date()
        m.upsert(Activity(id: "a", title: "Old", createdAt: t))
        m.upsert(Activity(id: "a", title: "New", createdAt: t.addingTimeInterval(50)))
        XCTAssertEqual(m.count, 1)
        XCTAssertEqual(m.activity(id: "a")?.title, "New")
        XCTAssertEqual(m.activity(id: "a")?.createdAt, t)
    }

    func testProgressIsClamped() {
        var a = Activity(title: "x", progress: 4)
        XCTAssertEqual(a.progress, 1)
        a.progress = -3
        XCTAssertEqual(a.progress, 0)
    }

    func testUpdateAndEnd() {
        let m = ActivityManager()
        m.upsert(Activity(id: "a", title: "A"))
        XCTAssertTrue(m.update(id: "a") { $0.state = .completed })
        XCTAssertEqual(m.activity(id: "a")?.state, .completed)
        XCTAssertFalse(m.update(id: "zzz") { _ in })
        XCTAssertTrue(m.end(id: "a"))
        XCTAssertFalse(m.end(id: "a"))
    }

    func testRemoveExpiredUsesInjectedClock() {
        let now = Date()
        let m = ActivityManager(now: { now })
        m.upsert(Activity(id: "gone", title: "G", expiresAt: now.addingTimeInterval(-1)))
        m.upsert(Activity(id: "stay", title: "S", expiresAt: now.addingTimeInterval(60)))
        m.removeExpired()
        XCTAssertEqual(m.activities.map(\.id), ["stay"])
    }

    func testOnChangeFires() {
        let m = ActivityManager()
        var calls = 0
        m.onChange = { calls += 1 }
        m.upsert(Activity(id: "a", title: "A"))
        m.end(id: "a")
        XCTAssertEqual(calls, 2)
    }

    func testActivityCodableRoundTrip() throws {
        let a = Activity(id: "x", title: "T", subtitle: "S", progress: 0.4, priority: .high,
                         actions: [ActivityAction(id: "cancel", title: "Cancel", isDestructive: true)])
        let data = try JSONEncoder().encode(a)
        XCTAssertEqual(try JSONDecoder().decode(Activity.self, from: data), a)
    }

    func testActionRouting() {
        let m = ActivityManager()
        var got: [String] = []
        m.registerActionHandler(prefix: "timer.") { a, act in got.append("\(a):\(act)") }
        m.upsert(Activity(id: "timer.1", title: "T", actions: [ActivityAction(id: "pause", title: "Pause")]))
        XCTAssertTrue(m.perform(actionID: "pause", on: "timer.1"))
        XCTAssertFalse(m.perform(actionID: "nope", on: "timer.1"))
        XCTAssertFalse(m.perform(actionID: "pause", on: "other"))
        XCTAssertEqual(got, ["timer.1:pause"])
    }
}

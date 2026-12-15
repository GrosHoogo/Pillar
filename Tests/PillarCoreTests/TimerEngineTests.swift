import XCTest
@testable import PillarCore

private final class Clock: @unchecked Sendable {
    var date = Date(timeIntervalSince1970: 1_700_000_000)
    func advance(_ s: TimeInterval) { date = date.addingTimeInterval(s) }
}

@MainActor
final class TimerEngineTests: XCTestCase {
    func testCountdownFinishesAndRecordsHistory() {
        let c = Clock(); let e = TimerEngine(now: { c.date })
        var finished: [PillarTimer] = []
        e.onFinished = { finished.append($0) }
        let t = e.startCountdown(label: "Tea", duration: 60)
        c.advance(30); e.tick()
        XCTAssertEqual(e.timers.first?.remaining(at: c.date), 30)
        c.advance(31); e.tick()
        XCTAssertTrue(e.timers.isEmpty)
        XCTAssertEqual(finished.map(\.id), [t.id])
        XCTAssertEqual(e.history.first?.seconds, 60)
        XCTAssertTrue(e.history.first?.completed == true)
    }

    func testPauseExcludesPausedTime() {
        let c = Clock(); let e = TimerEngine(now: { c.date })
        let t = e.startCountdown(label: "x", duration: 100)
        c.advance(10); e.pause(id: t.id)
        c.advance(500); e.tick()
        XCTAssertEqual(e.timers.count, 1)
        e.resume(id: t.id)
        c.advance(20)
        XCTAssertEqual(e.timers[0].elapsed(at: c.date), 30)
    }

    func testStopwatchAndStopRecordsIncomplete() {
        let c = Clock(); let e = TimerEngine(now: { c.date })
        let s = e.startStopwatch(label: "sw")
        c.advance(42); e.stop(id: s.id)
        XCTAssertEqual(e.history.first?.seconds, 42)
        XCTAssertFalse(e.history.first!.completed)
    }

    func testMultipleConcurrentTimers() {
        let c = Clock(); let e = TimerEngine(now: { c.date })
        e.startCountdown(label: "a", duration: 10); e.startCountdown(label: "b", duration: 20)
        c.advance(15); e.tick()
        XCTAssertEqual(e.timers.map(\.label), ["b"])
    }

    func testVeryShortRunsAreNotRecorded() {
        let c = Clock(); let e = TimerEngine(now: { c.date })
        let s = e.startStopwatch(label: "x"); e.stop(id: s.id)
        XCTAssertTrue(e.history.isEmpty)
    }

    func testFocusStreak() {
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "UTC")!
        let c = Clock()
        let base = cal.startOfDay(for: c.date)
        let sessions = [0, 1, 2, 4].map { back in
            TimerSession(id: "\(back)", label: "f", kind: .pomodoroFocus,
                         startedAt: cal.date(byAdding: .day, value: -back, to: base)!.addingTimeInterval(3600),
                         seconds: 1500, completed: true)
        }
        let e2 = TimerEngine(now: { c.date }, history: sessions)
        XCTAssertEqual(e2.focusStreak(calendar: cal), 3)
    }

    func testPomodoroPlanLongBreak() {
        let p = PomodoroPlan()
        XCTAssertEqual(p.nextBreak(completedFocusSessions: 1).duration, p.shortBreak)
        XCTAssertEqual(p.nextBreak(completedFocusSessions: 4).duration, p.longBreak)
    }
}

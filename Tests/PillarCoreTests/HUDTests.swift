import XCTest
@testable import PillarCore

final class BatteryEventDetectorTests: XCTestCase {
    private func snap(_ p: Int, ac: Bool = false, charging: Bool = false, full: Bool = false) -> BatterySnapshot {
        BatterySnapshot(percent: p, isOnACPower: ac, isCharging: charging, isFullyCharged: full)
    }

    func testFirstSnapshotIsBaselineOnly() {
        var d = BatteryEventDetector()
        XCTAssertEqual(d.ingest(snap(80, ac: true)), [])
    }

    func testPlugAndUnplug() {
        var d = BatteryEventDetector()
        _ = d.ingest(snap(80))
        XCTAssertEqual(d.ingest(snap(80, ac: true, charging: true)), [.pluggedIn])
        XCTAssertEqual(d.ingest(snap(81)), [.unplugged])
    }

    func testLowThenCriticalFireOnceEach() {
        var d = BatteryEventDetector()
        _ = d.ingest(snap(25))
        XCTAssertEqual(d.ingest(snap(20)), [.low(percent: 20)])
        XCTAssertEqual(d.ingest(snap(19)), [])
        XCTAssertEqual(d.ingest(snap(10)), [.critical(percent: 10)])
        XCTAssertEqual(d.ingest(snap(9)), [])
    }

    func testRecoveredWhenPluggedIn() {
        var d = BatteryEventDetector()
        _ = d.ingest(snap(25)); _ = d.ingest(snap(15))
        XCTAssertEqual(d.ingest(snap(15, ac: true, charging: true)), [.pluggedIn, .recovered])
        // Dropping below again alerts again.
        _ = d.ingest(snap(15))
        XCTAssertEqual(d.ingest(snap(14)), [])
    }

    func testFullyChargedOnlyOnTransition() {
        var d = BatteryEventDetector()
        _ = d.ingest(snap(99, ac: true, charging: true))
        XCTAssertEqual(d.ingest(snap(100, ac: true, full: true)), [.fullyCharged])
        XCTAssertEqual(d.ingest(snap(100, ac: true, full: true)), [])
    }
}

final class HUDLevelTrackerTests: XCTestCase {
    func testBaselineThenChanges() {
        var t = HUDLevelTracker()
        XCTAssertFalse(t.update(level: 0.5, muted: false))
        XCTAssertFalse(t.update(level: 0.501, muted: false))
        XCTAssertTrue(t.update(level: 0.6, muted: false))
        XCTAssertTrue(t.update(level: 0.6, muted: true))
        XCTAssertFalse(t.update(level: 0.6, muted: true))
    }
}

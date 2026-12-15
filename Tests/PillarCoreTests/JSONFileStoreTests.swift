import XCTest
@testable import PillarCore

final class JSONFileStoreTests: XCTestCase {
    func testRoundTripAndDelete() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let store = JSONFileStore<[TimerSession]>(name: "h.json", directory: dir)
        XCTAssertNil(store.load())
        let s = TimerSession(id: "1", label: "x", kind: .pomodoroFocus, startedAt: Date(timeIntervalSince1970: 1_700_000_000),
                             seconds: 60, completed: true)
        try store.save([s])
        XCTAssertEqual(store.load(), [s])
        let mode = try FileManager.default.attributesOfItem(atPath: dir.appendingPathComponent("h.json").path)[.posixPermissions] as? Int
        XCTAssertEqual(mode, 0o600, "history files must be readable by the owner only")
        store.delete()
        XCTAssertNil(store.load())
    }

    func testCorruptFileYieldsNil() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: dir.appendingPathComponent("x.json"))
        XCTAssertNil(JSONFileStore<[Int]>(name: "x.json", directory: dir).load())
    }
}

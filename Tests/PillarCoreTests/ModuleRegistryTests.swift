import XCTest
@testable import PillarCore

@MainActor
final class ModuleRegistryTests: XCTestCase {
    final class Fake: PillarModule {
        let descriptor: ModuleDescriptor
        var starts = 0, stops = 0
        init(id: String, defaultEnabled: Bool = true) {
            descriptor = ModuleDescriptor(id: id, name: id, systemImage: "circle", summary: "", defaultEnabled: defaultEnabled)
        }
        func start(context: ModuleContext) { starts += 1 }
        func stop() { stops += 1 }
    }

    private func registry() -> ModuleRegistry {
        ModuleRegistry(context: ModuleContext(activities: ActivityManager(), presentNotice: { _ in }))
    }

    func testDefaultsAndOverrides() {
        let r = registry()
        let on = Fake(id: "on"), off = Fake(id: "off", defaultEnabled: false)
        r.register(on); r.register(off)
        r.apply(overrides: [:])
        XCTAssertEqual(on.starts, 1); XCTAssertEqual(off.starts, 0)
        r.apply(overrides: ["off": true, "on": false])
        XCTAssertEqual(off.starts, 1); XCTAssertEqual(on.stops, 1)
    }

    func testApplyIsIdempotent() {
        let r = registry(); let m = Fake(id: "m"); r.register(m)
        r.apply(overrides: [:]); r.apply(overrides: [:])
        XCTAssertEqual(m.starts, 1)
    }

    func testStopAll() {
        let r = registry(); let m = Fake(id: "m"); r.register(m)
        r.apply(overrides: [:]); r.stopAll()
        XCTAssertEqual(m.stops, 1); XCTAssertTrue(r.running.isEmpty)
    }

    func testNoticeClampsLevel() {
        XCTAssertEqual(IslandNotice(title: "x", systemImage: "a", level: 3).level, 1)
    }
}

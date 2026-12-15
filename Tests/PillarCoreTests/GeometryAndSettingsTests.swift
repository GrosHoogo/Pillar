import XCTest
@testable import PillarCore

final class IslandGeometryTests: XCTestCase {
    func testIdleMatchesPhysicalNotchExactly() {
        let notch = CGSize(width: 185, height: 38)
        XCTAssertEqual(IslandGeometry.size(for: .idle, notch: notch, scale: 1.4), notch)
    }

    func testSizesGrowWithMode() {
        let n = CGSize(width: 185, height: 38)
        let compact = IslandGeometry.size(for: .compact, notch: n)
        let multi = IslandGeometry.size(for: .multiActivity, notch: n)
        let expanded = IslandGeometry.size(for: .expanded, notch: n)
        XCTAssertGreaterThan(multi.width, compact.width)
        XCTAssertGreaterThan(expanded.height, compact.height)
    }

    func testScaleIsClamped() {
        let a = IslandGeometry.size(for: .expanded, notch: nil, scale: 100)
        let b = IslandGeometry.size(for: .expanded, notch: nil, scale: 1.5)
        XCTAssertEqual(a, b)
    }

    func testFrameIsTopCentered() {
        let screen = CGRect(x: 100, y: 0, width: 1000, height: 800)
        let f = IslandGeometry.frame(for: CGSize(width: 200, height: 40), in: screen)
        XCTAssertEqual(f, CGRect(x: 500, y: 760, width: 200, height: 40))
    }
}

@MainActor
final class SettingsStoreTests: XCTestCase {
    private func makeDefaults() -> UserDefaults {
        let name = "pillar.tests.\(UUID().uuidString)"
        let d = UserDefaults(suiteName: name)!
        d.removePersistentDomain(forName: name)
        return d
    }

    func testPersistsAcrossInstances() {
        let d = makeDefaults()
        let a = SettingsStore(defaults: d)
        a.update { $0.hoverToExpand = false; $0.display = .specific(42); $0.sizeScale = 1.2 }
        let b = SettingsStore(defaults: d)
        XCTAssertEqual(b.settings.hoverToExpand, false)
        XCTAssertEqual(b.settings.display, .specific(42))
        XCTAssertEqual(b.settings.sizeScale, 1.2)
    }

    func testResetRestoresDefaults() {
        let s = SettingsStore(defaults: makeDefaults())
        s.update { $0.hoverToExpand = false }
        s.reset()
        XCTAssertEqual(s.settings, PillarSettings())
    }

    func testDecodingIsTolerantOfMissingKeys() throws {
        let s = try JSONDecoder().decode(PillarSettings.self, from: Data("{\"sizeScale\":1.3}".utf8))
        XCTAssertEqual(s.sizeScale, 1.3)
        XCTAssertTrue(s.hoverToExpand)
    }

    func testOnChangeOnlyFiresForRealChanges() {
        let s = SettingsStore(defaults: makeDefaults())
        var n = 0
        s.onChange = { _ in n += 1 }
        s.update { $0.hoverToExpand = true }
        s.update { $0.hoverToExpand = false }
        XCTAssertEqual(n, 1)
    }
}

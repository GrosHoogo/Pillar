import XCTest
@testable import PillarCore

final class InterfaceOptionsTests: XCTestCase {
    func testStyleResolution() {
        let notch = CGSize(width: 179, height: 32)
        XCTAssertEqual(IslandGeometry.resolve(.automatic, notch: notch), .notch)
        XCTAssertEqual(IslandGeometry.resolve(.automatic, notch: nil), .pill)
        XCTAssertEqual(IslandGeometry.resolve(.pill, notch: notch), .pill)
        XCTAssertEqual(IslandGeometry.resolve(.notch, notch: nil), .notch)
    }

    func testPillIgnoresPhysicalNotchAndSitsBelowIt() {
        let notch = CGSize(width: 179, height: 32)
        let pill = IslandGeometry.size(for: .compact, notch: notch, style: .pill)
        XCTAssertEqual(pill.width, IslandGeometry.pillCore.width + 110)
        XCTAssertEqual(IslandGeometry.size(for: .idle, notch: notch, style: .pill), IslandGeometry.pillIdle)
        XCTAssertEqual(IslandGeometry.topMargin(style: .pill, notch: notch), 32 + IslandGeometry.pillTopGap)
        XCTAssertEqual(IslandGeometry.topMargin(style: .pill, notch: nil), IslandGeometry.pillTopGap)
        XCTAssertEqual(IslandGeometry.topMargin(style: .notch, notch: notch), 0)
    }

    func testNotchStyleIdleStillMatchesHardware() {
        let notch = CGSize(width: 179, height: 32)
        XCTAssertEqual(IslandGeometry.size(for: .idle, notch: notch, scale: 1.4), notch)
    }

    func testFrameHonorsTopMargin() {
        let screen = CGRect(x: 0, y: 0, width: 1000, height: 800)
        let f = IslandGeometry.frame(for: CGSize(width: 200, height: 30), in: screen, topMargin: 6)
        XCTAssertEqual(f.maxY, 794)
    }

    func testLanguageResolution() {
        XCTAssertEqual(AppLanguage.english.resolvedCode(preferred: ["fr-FR"]), "en")
        XCTAssertEqual(AppLanguage.french.resolvedCode(preferred: ["en-US"]), "fr")
        XCTAssertEqual(AppLanguage.system.resolvedCode(preferred: ["de-DE", "fr-CA", "en-US"]), "fr")
        XCTAssertEqual(AppLanguage.system.resolvedCode(preferred: ["de-DE"]), "en")
        XCTAssertEqual(AppLanguage.system.resolvedCode(preferred: []), "en")
    }

    func testNewSettingsRoundTripAndTolerateJunk() throws {
        var s = PillarSettings()
        s.islandStyle = .pill; s.theme = .ocean; s.language = .french
        s.expandTrigger = .click; s.swipeToOpen = true; s.gestureSensitivity = .high
        let back = try JSONDecoder().decode(PillarSettings.self, from: JSONEncoder().encode(s))
        XCTAssertEqual(back, s)

        let junk = Data(#"{"theme":"neon","islandStyle":42,"language":"klingon"}"#.utf8)
        let decoded = try JSONDecoder().decode(PillarSettings.self, from: junk)
        XCTAssertEqual(decoded.theme, .midnight)
        XCTAssertEqual(decoded.islandStyle, .automatic)
        XCTAssertEqual(decoded.language, .system)
    }

    func testSwipeFiresOncePerGesture() {
        var r = SwipeRecognizer(threshold: 50)
        r.begin()
        XCTAssertNil(r.add(dx: -20, dy: 1, at: 0))
        XCTAssertNil(r.add(dx: -20, dy: 1, at: 0.01))
        XCTAssertEqual(r.add(dx: -20, dy: 1, at: 0.02), .left)
        XCTAssertNil(r.add(dx: -40, dy: 0, at: 0.03), "momentum must not fire twice")
        r.end()
    }

    func testDiagonalAndShortMovesAreIgnored() {
        var r = SwipeRecognizer(threshold: 50)
        r.begin()
        XCTAssertNil(r.add(dx: 40, dy: 38, at: 0))
        XCTAssertNil(r.add(dx: 30, dy: 30, at: 0.1))
        r.end()
        r.begin()
        XCTAssertNil(r.add(dx: 10, dy: 0, at: 1))
    }

    func testCooldownBlocksRapidSecondSwipe() {
        var r = SwipeRecognizer(threshold: 30, cooldown: 0.5)
        r.begin(); XCTAssertEqual(r.add(dx: 40, dy: 0, at: 10), .right); r.end()
        r.begin(); XCTAssertNil(r.add(dx: 40, dy: 0, at: 10.2)); r.end()
        r.begin(); XCTAssertEqual(r.add(dx: 0, dy: 40, at: 11), .down)
    }

    func testSensitivityOrdering() {
        XCTAssertGreaterThan(GestureSensitivity.low.threshold, GestureSensitivity.medium.threshold)
        XCTAssertGreaterThan(GestureSensitivity.medium.threshold, GestureSensitivity.high.threshold)
    }
}

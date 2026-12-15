import XCTest
@testable import PillarCore

final class NowPlayingTests: XCTestCase {
    func testParsesAppleMusic() throws {
        let info: [String: Any] = ["Player State": "Playing", "Name": "Song", "Artist": "A", "Album": "B",
                                   "Total Time": 200_000, "Persistent ID": NSNumber(value: 42)]
        let t = try XCTUnwrap(NowPlayingParser.parse(source: .appleMusic, userInfo: info))
        XCTAssertEqual(t.title, "Song"); XCTAssertEqual(t.duration, 200); XCTAssertTrue(t.isPlaying)
        XCTAssertEqual(t.trackID, "42"); XCTAssertNil(t.position)
    }

    func testParsesSpotifyWithPosition() throws {
        let info: [String: Any] = ["Player State": "Paused", "Name": "S", "Duration": 100_000,
                                   "Playback Position": 25.5, "Track ID": "spotify:track:1"]
        let t = try XCTUnwrap(NowPlayingParser.parse(source: .spotify, userInfo: info))
        XCTAssertEqual(t.state, .paused); XCTAssertEqual(t.position, 25.5); XCTAssertEqual(t.progress(), 0.255)
    }

    func testStoppedOrIncompleteIsNil() {
        XCTAssertNil(NowPlayingParser.parse(source: .spotify, userInfo: ["Player State": "Stopped"]))
        XCTAssertNil(NowPlayingParser.parse(source: .spotify, userInfo: ["Player State": "Playing"]))
        XCTAssertNil(NowPlayingParser.parse(source: .spotify, userInfo: ["Player State": "Playing", "Name": ""]))
    }

    func testPositionInterpolatesOnlyWhilePlayingAndClamps() {
        let t0 = Date()
        var t = NowPlayingTrack(source: .spotify, title: "x", duration: 100, state: .playing, position: 10, positionSampledAt: t0)
        XCTAssertEqual(t.currentPosition(at: t0.addingTimeInterval(5)), 15)
        XCTAssertEqual(t.currentPosition(at: t0.addingTimeInterval(500)), 100)
        t.state = .paused
        XCTAssertEqual(t.currentPosition(at: t0.addingTimeInterval(5)), 10)
    }

    func testNotificationNames() {
        XCTAssertEqual(NowPlayingParser.source(forNotification: "com.apple.Music.playerInfo"), .appleMusic)
        XCTAssertNil(NowPlayingParser.source(forNotification: "nope"))
    }

    func testScripts() {
        XCTAssertEqual(PlayerCommand.next.appleScript(for: .appleMusic), "tell application \"Music\" to next track")
        XCTAssertEqual(PlayerCommand.seek(12.9).appleScript(for: .spotify), "tell application \"Spotify\" to set player position to 12")
        XCTAssertEqual(PlayerCommand.seek(-4).appleScript(for: .spotify), "tell application \"Spotify\" to set player position to 0")
    }
}

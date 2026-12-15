import XCTest
@testable import PillarCore

final class LyricsTests: XCTestCase {
    func testParsesLRCWithMultipleStampsAndSorts() {
        let lrc = "[00:12.50] second\n[00:01.00][00:30.00] repeated\n[ar:Artist]\nnoise\n[01:00.00]"
        let lines = LRCParser.parse(lrc)
        XCTAssertEqual(lines.map(\.time), [1, 12.5, 30, 60])
        XCTAssertEqual(lines[0].text, "repeated"); XCTAssertEqual(lines[1].text, "second"); XCTAssertEqual(lines[3].text, "")
    }
    func testCurrentIndex() {
        let l = LRCParser.parse("[00:05.00]a\n[00:10.00]b")
        XCTAssertNil(LRCParser.currentIndex(in: l, at: 1))
        XCTAssertEqual(LRCParser.currentIndex(in: l, at: 5), 0)
        XCTAssertEqual(LRCParser.currentIndex(in: l, at: 99), 1)
    }
    func testLRCLIBURL() {
        let u = NowPlayingOnline.lrclibURL(artist: "A & B", title: "T", album: "", duration: 200.4)
        XCTAssertEqual(u?.host, "lrclib.net")
        XCTAssertTrue(u!.absoluteString.contains("artist_name=A%20%26%20B") || u!.absoluteString.contains("artist_name=A%20&%20B"))
        XCTAssertTrue(u!.absoluteString.contains("duration=200"))
    }
    func testSyncedLyricsExtraction() {
        let json = #"{"syncedLyrics":"[00:01.00]hi","plainLyrics":"hi"}"#
        XCTAssertEqual(NowPlayingOnline.syncedLyrics(fromLRCLIB: Data(json.utf8))?.first?.text, "hi")
        XCTAssertNil(NowPlayingOnline.syncedLyrics(fromLRCLIB: Data(#"{"syncedLyrics":null}"#.utf8)))
    }
    func testSpotifyOEmbed() {
        XCTAssertNotNil(NowPlayingOnline.spotifyOEmbedURL(trackID: "spotify:track:4uLU6hMCjMI75M1A2tKUQC"))
        XCTAssertNil(NowPlayingOnline.spotifyOEmbedURL(trackID: "spotify:track:../x"))
        XCTAssertNil(NowPlayingOnline.spotifyOEmbedURL(trackID: nil))
        let ok = #"{"thumbnail_url":"https://image-cdn-ak.spotifycdn.com/image/abc"}"#
        let bad = #"{"thumbnail_url":"https://evil.example/x.png"}"#
        let http = #"{"thumbnail_url":"http://i.scdn.co/image/abc"}"#
        XCTAssertNotNil(NowPlayingOnline.spotifyThumbnail(fromOEmbed: Data(ok.utf8)))
        XCTAssertNil(NowPlayingOnline.spotifyThumbnail(fromOEmbed: Data(bad.utf8)))
        XCTAssertNil(NowPlayingOnline.spotifyThumbnail(fromOEmbed: Data(http.utf8)))
    }
}

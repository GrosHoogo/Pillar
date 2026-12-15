import XCTest
@testable import PillarCore

final class DownloadTrackerTests: XCTestCase {
    func testChromeLifecycle() {
        var t = DownloadTracker()
        XCTAssertEqual(t.ingest(["a.txt"]), [])
        XCTAssertEqual(t.ingest(["a.txt", "movie.mp4.crdownload"]), [.started(name: "movie.mp4")])
        XCTAssertEqual(t.ingest(["a.txt", "movie.mp4.crdownload"]), [])
        XCTAssertEqual(t.ingest(["a.txt", "movie.mp4"]), [.completed(name: "movie.mp4")])
    }

    func testCancelledWhenNoFinalFile() {
        var t = DownloadTracker()
        _ = t.ingest(["x.zip.part"])
        XCTAssertEqual(t.ingest([]), [.cancelled(name: "x.zip")])
    }

    func testSafariAndConcurrent() {
        var t = DownloadTracker()
        XCTAssertEqual(t.ingest(["b.dmg.download", "c.pdf.crdownload"]), [.started(name: "b.dmg"), .started(name: "c.pdf")])
        XCTAssertEqual(t.ingest(["b.dmg", "c.pdf.crdownload"]), [.completed(name: "b.dmg")])
    }

    func testBaseName() {
        XCTAssertEqual(DownloadTracker.baseName(ofPartial: "a.b.CRDOWNLOAD"), "a.b")
        XCTAssertNil(DownloadTracker.baseName(ofPartial: "notes.txt"))
        XCTAssertNil(DownloadTracker.baseName(ofPartial: ".crdownload"))
    }
}

import XCTest
@testable import PillarCore

@MainActor
final class ClipboardStoreTests: XCTestCase {
    private func text(_ s: String, at t: TimeInterval = 0) -> ClipboardItem {
        ClipboardItem(kind: .text, text: s, copiedAt: Date(timeIntervalSince1970: t))
    }

    func testDeduplicationMovesToTopAndKeepsFlags() {
        let s = ClipboardStore()
        let a = s.add(text("a")); s.add(text("b"))
        s.toggleFavorite(id: a.id)
        s.add(text("a", at: 5))
        XCTAssertEqual(s.items.map(\.text), ["a", "b"])
        XCTAssertTrue(s.items[0].isFavorite)
    }

    func testLimitKeepsPinnedAndFavorites() {
        let s = ClipboardStore(limit: 2)
        let p = s.add(text("pinned")); s.togglePinned(id: p.id)
        s.add(text("1")); s.add(text("2")); s.add(text("3"))
        XCTAssertEqual(s.items.count, 2)
        XCTAssertTrue(s.items.contains { $0.text == "pinned" })
        XCTAssertTrue(s.items.contains { $0.text == "3" })
    }

    func testSearchFilterAndPinnedOrdering() {
        let s = ClipboardStore()
        s.add(text("Hello world", at: 1)); let b = s.add(text("hello again", at: 2)); s.add(text("other", at: 3))
        s.togglePinned(id: s.items.first { $0.text == "Hello world" }!.id)
        _ = b
        XCTAssertEqual(s.results(matching: "HELLO").map(\.text), ["Hello world", "hello again"])
        XCTAssertEqual(s.results(kind: .url), [])
    }

    func testClearKeepsPinnedByDefault() {
        let s = ClipboardStore()
        let a = s.add(text("a")); s.add(text("b")); s.togglePinned(id: a.id)
        s.clear()
        XCTAssertEqual(s.items.map(\.text), ["a"])
        s.clear(includingPinned: true)
        XCTAssertTrue(s.items.isEmpty)
    }

    func testClassifier() {
        XCTAssertEqual(ClipboardClassifier.kind(forText: "https://apple.com/mac"), .url)
        XCTAssertEqual(ClipboardClassifier.kind(forText: "me@example.com"), .email)
        XCTAssertEqual(ClipboardClassifier.kind(forText: "#FF8800"), .color)
        XCTAssertEqual(ClipboardClassifier.kind(forText: "rgb(10, 20, 30)"), .color)
        XCTAssertEqual(ClipboardClassifier.kind(forText: "not a url https://x.com"), .text)
        XCTAssertEqual(ClipboardClassifier.kind(forText: "line1\nline2"), .text)
        XCTAssertEqual(ClipboardClassifier.kind(forText: "ftp://a.b"), .text)
    }

    func testPrivacyPolicy() {
        let p = ClipboardPrivacyPolicy()
        XCTAssertFalse(p.shouldRecord(frontmostBundleID: "com.bitwarden.desktop", pasteboardTypes: []))
        XCTAssertFalse(p.shouldRecord(frontmostBundleID: "com.apple.Safari", pasteboardTypes: ["org.nspasteboard.ConcealedType"]))
        XCTAssertTrue(p.shouldRecord(frontmostBundleID: "com.apple.Safari", pasteboardTypes: ["public.utf8-plain-text"]))
        XCTAssertTrue(p.shouldRecord(frontmostBundleID: nil, pasteboardTypes: []))
    }
}

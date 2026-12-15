import XCTest
@testable import PillarCore

final class CalculatorTests: XCTestCase {
    func testPrecedenceAndParens() {
        XCTAssertEqual(Calculator.evaluate("2+3*4"), 14)
        XCTAssertEqual(Calculator.evaluate("(2+3)*4"), 20)
        XCTAssertEqual(Calculator.evaluate("2^3^2"), 512)
        XCTAssertEqual(Calculator.evaluate("-3+5"), 2)
        XCTAssertEqual(Calculator.evaluate("10 % 4"), 2)
        XCTAssertEqual(Calculator.evaluate("2×3÷6"), 1)
    }
    func testFunctionsAndConstants() {
        XCTAssertEqual(Calculator.evaluate("sqrt(16)+abs(-2)"), 6)
        XCTAssertEqual(Calculator.evaluate("pi")!, Double.pi, accuracy: 1e-12)
    }
    func testInvalidInputIsNil() {
        for bad in ["", "2+", "1/0", "sqrt(-1)", "foo(1)", "2 3", "((1)", "system(1)", "1e999999"] {
            XCTAssertNil(Calculator.evaluate(bad), bad)
        }
    }
    func testLooksLikeExpression() {
        XCTAssertTrue(Calculator.looksLikeExpression("12*3"))
        XCTAssertTrue(Calculator.looksLikeExpression("sqrt(9)"))
        XCTAssertFalse(Calculator.looksLikeExpression("42"))
        XCTAssertFalse(Calculator.looksLikeExpression("safari"))
        XCTAssertFalse(Calculator.looksLikeExpression("-5"))
    }
    func testFormat() {
        XCTAssertEqual(Calculator.format(14), "14")
        XCTAssertEqual(Calculator.format(1.0 / 3.0), "0.3333333333")
    }
}

final class FuzzyMatcherTests: XCTestCase {
    func testSubsequenceAndRanking() throws {
        XCTAssertNil(FuzzyMatcher.score(query: "xyz", candidate: "Safari"))
        let prefix = try XCTUnwrap(FuzzyMatcher.score(query: "saf", candidate: "Safari"))
        let scattered = try XCTUnwrap(FuzzyMatcher.score(query: "saf", candidate: "System Audio Format"))
        XCTAssertGreaterThan(prefix, scattered)
        XCTAssertEqual(FuzzyMatcher.score(query: "", candidate: "anything"), 0)
    }
    func testWordBoundaryBeatsMidWord() throws {
        let a = try XCTUnwrap(FuzzyMatcher.score(query: "ss", candidate: "Start Settings"))
        let b = try XCTUnwrap(FuzzyMatcher.score(query: "ss", candidate: "Passport"))
        XCTAssertGreaterThan(a, b)
    }
}

final class SearchEngineTests: XCTestCase {
    func testURLEncoding() {
        let e = SearchEngine.defaults[0]
        XCTAssertEqual(e.url(for: "swift & c++")?.absoluteString, "https://www.google.com/search?q=swift%20%26%20c%2B%2B")
    }
    func testRejectsNonHTTPTemplates() {
        XCTAssertNil(SearchEngine(name: "x", keyword: "x", template: "file:///etc/passwd?%s").url(for: "a"))
        XCTAssertNil(SearchEngine(name: "x", keyword: "x", template: "https://a.b/").url(for: "a"))
    }
    func testParse() {
        XCTAssertEqual(SearchEngine.parse("gh swift", engines: SearchEngine.defaults)?.query, "swift")
        XCTAssertNil(SearchEngine.parse("gh", engines: SearchEngine.defaults))
        XCTAssertNil(SearchEngine.parse("zz hello", engines: SearchEngine.defaults))
    }
}

@MainActor
final class PaletteEngineTests: XCTestCase {
    func testMergesRanksAndDedupes() {
        let engine = PaletteEngine()
        let commands = CommandsProvider()
        var ran = ""
        commands.commands = [
            PaletteCommand(id: "settings", title: "Open Settings", systemImage: "gear") { ran = "settings" },
            PaletteCommand(id: "quit", title: "Quit Pillar", systemImage: "power", keywords: ["exit"]) { ran = "quit" },
        ]
        engine.providers = [commands, CalculatorProvider(copy: { _ in })]
        XCTAssertEqual(engine.search("set").first?.id, "settings")
        XCTAssertEqual(engine.search("exit").first?.id, "quit")
        XCTAssertEqual(engine.search("2+2").first?.title, "= 4")
        engine.search("set").first?.action()
        XCTAssertEqual(ran, "settings")
    }
}

final class CustomCommandTests: XCTestCase {
    func testParseFiltersUnsafeTargets() {
        let json = """
        [{"title":"Docs","target":"https://developer.apple.com"},
         {"title":"Evil","target":"javascript:alert(1)"},
         {"title":"Shell","target":"rm -rf /"},
         {"title":"","target":"https://a.b"},
         {"title":"Notes","target":"/System/Applications/Notes.app"}]
        """
        XCTAssertEqual(CustomCommand.parse(Data(json.utf8)).map(\.title), ["Docs", "Notes"])
    }
    func testGarbageYieldsEmpty() { XCTAssertTrue(CustomCommand.parse(Data("{}".utf8)).isEmpty) }
}

import Foundation
import XCTest

/// Guards the string tables: every key exists in both languages and format placeholders match.
final class LocalizationTests: XCTestCase {
    private func table(_ lang: String) throws -> [String: String] {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let url = root.appendingPathComponent("Resources/\(lang).lproj/Localizable.strings")
        let dict = NSDictionary(contentsOf: url) as? [String: String]
        return try XCTUnwrap(dict, "could not parse \(url.path)")
    }

    private func placeholders(_ s: String) -> [String] {
        let re = try! NSRegularExpression(pattern: "%(?:lld|@|d|f)")
        let ns = s as NSString
        return re.matches(in: s, range: NSRange(location: 0, length: ns.length)).map { ns.substring(with: $0.range) }
    }

    func testBothLanguagesHaveTheSameKeys() throws {
        let en = try table("en"), fr = try table("fr")
        XCTAssertEqual(Set(en.keys), Set(fr.keys))
        XCTAssertGreaterThan(fr.count, 150)
    }

    func testPlaceholdersMatchTheSource() throws {
        let fr = try table("fr")
        for (key, value) in fr {
            XCTAssertEqual(placeholders(key), placeholders(value), "placeholder mismatch for “\(key)”")
            XCTAssertFalse(value.trimmingCharacters(in: .whitespaces).isEmpty, "empty translation for “\(key)”")
        }
    }
}

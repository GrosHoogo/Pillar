import Foundation

/// Runtime language switching on top of the standard `.lproj` string tables.
///
/// SwiftUI literals (`Text("Home")`) are looked up through the `\.locale` environment; strings built in
/// code go through `L10n.tr`. English is the source language and the fallback.
enum L10n {
    nonisolated(unsafe) private static var code = "en"
    nonisolated(unsafe) private static var bundle: Bundle = .main

    static var locale: Locale { Locale(identifier: code) }

    static func setLanguage(_ code: String) {
        self.code = code
        if let path = Bundle.main.path(forResource: code, ofType: "lproj"), let b = Bundle(path: path) {
            bundle = b
        } else {
            bundle = .main
        }
    }

    private static let missing = "\u{1}"

    private static func lookup(_ key: String) -> String? {
        let r = bundle.localizedString(forKey: key, value: missing, table: nil)
        return r == missing ? nil : r
    }

    /// Translates a message. Exact keys win; otherwise whole numbers are treated as `%lld` placeholders
    /// ("5 min timer" → key "%lld min timer"), so strings built with interpolation still translate.
    static func tr(_ text: String) -> String {
        if let exact = lookup(text) { return exact }
        let digits = try? NSRegularExpression(pattern: "[0-9]+")
        let ns = text as NSString
        let matches = digits?.matches(in: text, range: NSRange(location: 0, length: ns.length)) ?? []
        guard !matches.isEmpty else { return text }
        var template = text
        var numbers: [Int64] = []
        for m in matches.reversed() {
            numbers.insert(Int64(ns.substring(with: m.range)) ?? 0, at: 0)
            template = (template as NSString).replacingCharacters(in: m.range, with: "%lld")
        }
        guard let format = lookup(template) else { return text }
        return String(format: format, locale: locale, arguments: numbers.map { $0 as CVarArg })
    }

    /// Translates a format string (`"%@ finished"`), then fills it in.
    static func tr(_ key: String, _ args: CVarArg...) -> String {
        String(format: lookup(key) ?? key, locale: locale, arguments: args)
    }
}

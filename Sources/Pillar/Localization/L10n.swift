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

    /// Translates a key; returns the key itself when no translation exists.
    static func tr(_ key: String) -> String {
        bundle.localizedString(forKey: key, value: key, table: nil)
    }

    /// Translates a format string, then fills it in.
    static func tr(_ key: String, _ args: CVarArg...) -> String {
        String(format: tr(key), locale: locale, arguments: args)
    }
}

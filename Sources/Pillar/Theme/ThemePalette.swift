import PillarCore
import SwiftUI

/// Colors for one island theme. The top color stays near-black so the island still merges with the notch.
struct ThemePalette: Equatable, Sendable {
    let top: Color
    let bottom: Color
    let accent: Color
    /// Name shown in the Settings tab.
    let name: String

    init(_ theme: IslandTheme) {
        switch theme {
        case .midnight:
            self.init(top: .black, bottom: Color(white: 0.09), accent: .white, name: "Midnight")
        case .graphite:
            self.init(top: Color(white: 0.02), bottom: Color(white: 0.20), accent: Color(white: 0.85), name: "Graphite")
        case .ocean:
            self.init(top: Color(red: 0, green: 0.02, blue: 0.04), bottom: Color(red: 0.03, green: 0.20, blue: 0.34),
                      accent: Color(red: 0.35, green: 0.78, blue: 1), name: "Ocean")
        case .forest:
            self.init(top: Color(red: 0, green: 0.03, blue: 0.01), bottom: Color(red: 0.04, green: 0.22, blue: 0.14),
                      accent: Color(red: 0.42, green: 0.88, blue: 0.55), name: "Forest")
        case .sunset:
            self.init(top: Color(red: 0.04, green: 0.01, blue: 0.01), bottom: Color(red: 0.34, green: 0.12, blue: 0.10),
                      accent: Color(red: 1, green: 0.62, blue: 0.36), name: "Sunset")
        case .violet:
            self.init(top: Color(red: 0.02, green: 0, blue: 0.04), bottom: Color(red: 0.20, green: 0.09, blue: 0.34),
                      accent: Color(red: 0.74, green: 0.58, blue: 1), name: "Violet")
        }
    }

    private init(top: Color, bottom: Color, accent: Color, name: String) {
        self.top = top; self.bottom = bottom; self.accent = accent; self.name = name
    }
}

private struct ThemePaletteKey: EnvironmentKey {
    static let defaultValue = ThemePalette(.midnight)
}

extension EnvironmentValues {
    var themePalette: ThemePalette {
        get { self[ThemePaletteKey.self] }
        set { self[ThemePaletteKey.self] = newValue }
    }
}

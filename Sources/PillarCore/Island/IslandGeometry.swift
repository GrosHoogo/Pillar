import CoreGraphics

/// Pure layout math for the island. All values are in points.
public enum IslandGeometry {
    /// Size used when a display has no physical notch.
    public static let virtualNotch = CGSize(width: 200, height: 32)
    /// Idle footprint on displays without a notch (a thin hover target).
    public static let virtualIdle = CGSize(width: 120, height: 8)

    /// Core size of the floating pill (the part the compact layouts grow from).
    public static let pillCore = CGSize(width: 120, height: 32)
    /// Idle footprint of the pill: a small visible capsule.
    public static let pillIdle = CGSize(width: 96, height: 24)
    /// Gap between the top edge (or the notch) and a floating pill.
    public static let pillTopGap: CGFloat = 6

    /// The silhouette actually drawn, after resolving `.automatic`.
    public enum ResolvedStyle: Sendable { case notch, pill }

    public static func resolve(_ style: IslandStyle, notch: CGSize?) -> ResolvedStyle {
        switch style {
        case .notch: .notch
        case .pill: .pill
        case .automatic: notch == nil ? .pill : .notch
        }
    }

    /// Distance between the top of the screen and the top of the island.
    public static func topMargin(style: ResolvedStyle, notch: CGSize?) -> CGFloat {
        style == .pill ? (notch?.height ?? 0) + pillTopGap : 0
    }

    /// Size of the island for a mode.
    /// - Parameters:
    ///   - notch: the physical notch size, or `nil` for a virtual island.
    ///   - style: `.pill` ignores the notch and sizes from `pillCore`.
    public static func size(for mode: IslandMode, notch: CGSize?, scale: CGFloat = 1,
                            style: ResolvedStyle = .notch) -> CGSize {
        let notch = style == .pill ? nil : notch
        let base = style == .pill ? pillCore : (notch ?? virtualNotch)
        let raw: CGSize
        switch mode {
        case .idle: raw = style == .pill ? pillIdle : (notch ?? virtualIdle)
        case .compact: raw = CGSize(width: base.width + 110, height: base.height)
        case .multiActivity: raw = CGSize(width: base.width + 170, height: base.height)
        case .notification: raw = CGSize(width: max(base.width + 180, 380), height: base.height + 56)
        case .media: raw = CGSize(width: max(base.width + 190, 380), height: base.height + 132)
        case .expanded: raw = CGSize(width: max(base.width + 640, 820), height: base.height + 372)
        }
        // The idle footprint on a physical notch must match the hardware exactly.
        if mode == .idle, notch != nil { return raw }
        let s = min(max(scale, 0.7), 1.5)
        return CGSize(width: raw.width * s, height: raw.height * s)
    }

    /// Frame (AppKit coordinates, origin bottom-left) pinned to the top-center of a screen.
    public static func frame(for size: CGSize, in screenFrame: CGRect, horizontalOffset: CGFloat = 0,
                             topMargin: CGFloat = 0) -> CGRect {
        CGRect(
            x: screenFrame.midX - size.width / 2 + horizontalOffset,
            y: screenFrame.maxY - size.height - topMargin,
            width: size.width,
            height: size.height)
    }
}

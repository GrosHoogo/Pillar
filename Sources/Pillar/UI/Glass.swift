import SwiftUI

/// Liquid Glass helpers. On macOS 26+ they use Apple's `glassEffect`; on macOS 14–15 they fall back to
/// a translucent material with a hairline border so the layout stays identical.
extension View {
    @ViewBuilder
    func glass<S: Shape>(in shape: S, tint: Color? = nil, interactive: Bool = false) -> some View {
        if #available(macOS 26, *) {
            self.glassEffect(glassStyle(tint: tint, interactive: interactive), in: shape)
        } else {
            self.modifier(FallbackGlass(shape: shape, tint: tint))
        }
    }

    func glassCard(cornerRadius: CGFloat = 18) -> some View {
        glass(in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }

    func glassCapsule(tint: Color? = nil, interactive: Bool = true) -> some View {
        glass(in: Capsule(), tint: tint, interactive: interactive)
    }

    func glassCircle(tint: Color? = nil) -> some View {
        glass(in: Circle(), tint: tint, interactive: true)
    }
}

@available(macOS 26, *)
private func glassStyle(tint: Color?, interactive: Bool) -> Glass {
    var style = Glass.regular
    if let tint { style = style.tint(tint) }
    if interactive { style = style.interactive() }
    return style
}

/// Lets nearby glass shapes blend and morph together (macOS 26+); a plain container otherwise.
struct GlassGroup<Content: View>: View {
    var spacing: CGFloat = 8
    @ViewBuilder var content: Content

    var body: some View {
        if #available(macOS 26, *) {
            GlassEffectContainer(spacing: spacing) { content }
        } else {
            content
        }
    }
}

/// macOS 14–15 look-alike: blurred material, faint tint and a hairline border.
private struct FallbackGlass<S: Shape>: ViewModifier {
    let shape: S
    let tint: Color?

    func body(content: Content) -> some View {
        let fill: Color = tint ?? Color.white.opacity(0.06)
        return content
            .background(fill, in: shape)
            .background(Material.ultraThin, in: shape)
            .overlay(shape.stroke(Color.white.opacity(0.14), lineWidth: 0.5))
    }
}

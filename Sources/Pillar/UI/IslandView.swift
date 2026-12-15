import PillarCore
import SwiftUI

/// Island silhouette. Notch style: flat top that merges with the notch/menu bar. Pill style: all corners rounded.
struct IslandShape: Shape {
    var bottomRadius: CGFloat
    var topRadius: CGFloat = 0

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(bottomRadius, topRadius) }
        set { bottomRadius = newValue.first; topRadius = newValue.second }
    }

    func path(in rect: CGRect) -> Path {
        let limit = min(rect.height / 2, rect.width / 2)
        let b = min(bottomRadius, limit)
        let t = min(topRadius, limit)
        var p = Path()
        p.move(to: CGPoint(x: rect.minX + t, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX - t, y: rect.minY))
        if t > 0 {
            p.addArc(center: CGPoint(x: rect.maxX - t, y: rect.minY + t), radius: t,
                     startAngle: .degrees(-90), endAngle: .degrees(0), clockwise: false)
        }
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - b))
        p.addArc(center: CGPoint(x: rect.maxX - b, y: rect.maxY - b), radius: b,
                 startAngle: .degrees(0), endAngle: .degrees(90), clockwise: false)
        p.addLine(to: CGPoint(x: rect.minX + b, y: rect.maxY))
        p.addArc(center: CGPoint(x: rect.minX + b, y: rect.maxY - b), radius: b,
                 startAngle: .degrees(90), endAngle: .degrees(180), clockwise: false)
        p.addLine(to: CGPoint(x: rect.minX, y: rect.minY + t))
        if t > 0 {
            p.addArc(center: CGPoint(x: rect.minX + t, y: rect.minY + t), radius: t,
                     startAngle: .degrees(180), endAngle: .degrees(270), clockwise: false)
        }
        p.closeSubpath()
        return p
    }
}

struct IslandView: View {
    let viewModel: IslandViewModel

    var body: some View {
        let mode = viewModel.mode
        let palette = ThemePalette(viewModel.theme)
        let shape = silhouette(for: mode)
        let s = viewModel.contentScale
        ZStack(alignment: .top) {
            shape
                .fill(mode == .expanded
                      ? AnyShapeStyle(LinearGradient(colors: [palette.top, palette.bottom], startPoint: .top, endPoint: .bottom))
                      : AnyShapeStyle(palette.top))

            content(for: mode)
                .transition(.opacity)
                .id(mode)
        }
        .overlay(alignment: .bottom) {
            if mode == .expanded {
                silhouette(for: mode).stroke(Color.white.opacity(0.10), lineWidth: 0.5)
            }
        }
        // Lay everything out at the base size, then scale it: "Island Size" resizes the content too,
        // instead of cropping it.
        .frame(width: viewModel.contentSize.width / s, height: viewModel.contentSize.height / s, alignment: .top)
        .clipShape(shape)
        .scaleEffect(s, anchor: .top)
        .frame(width: viewModel.contentSize.width, height: viewModel.contentSize.height, alignment: .top)
        .contentShape(Rectangle())
        .animation(Motion.content, value: mode)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .preferredColorScheme(.dark)
        .environment(\.themePalette, palette)
        .environment(\.locale, L10n.locale)
        .id(viewModel.languageCode)
    }

    /// Notch style keeps a flat top; pill style rounds every corner.
    private func silhouette(for mode: IslandMode) -> IslandShape {
        if viewModel.isPill {
            let r: CGFloat = mode == .expanded ? 30 : (mode == .idle ? 12 : 18)
            return IslandShape(bottomRadius: r, topRadius: r)
        }
        return IslandShape(bottomRadius: mode == .expanded ? 28 : 16)
    }

    @ViewBuilder
    private func content(for mode: IslandMode) -> some View {
        switch mode {
        case .idle:
            Color.clear
        case .compact, .multiActivity:
            CompactActivityView(activities: viewModel.activities.activities, notch: viewModel.layoutNotch, nowPlaying: viewModel.nowPlaying)
        case .notification:
            if let notice = viewModel.notice { NoticeView(notice: notice, notch: viewModel.layoutNotch) }
        case .media:
            MediaBannerView(store: viewModel.nowPlaying, notch: viewModel.layoutNotch)
        case .expanded:
            ExpandedIslandView(viewModel: viewModel)
        }
    }
}

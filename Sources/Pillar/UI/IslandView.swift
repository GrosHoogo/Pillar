import PillarCore
import SwiftUI

/// Black island silhouette: flat top (merges with the notch/menu bar), rounded bottom corners.
struct IslandShape: Shape {
    var bottomRadius: CGFloat

    var animatableData: CGFloat {
        get { bottomRadius }
        set { bottomRadius = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let r = min(bottomRadius, rect.height / 2, rect.width / 2)
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - r))
        p.addArc(center: CGPoint(x: rect.maxX - r, y: rect.maxY - r), radius: r,
                 startAngle: .degrees(0), endAngle: .degrees(90), clockwise: false)
        p.addLine(to: CGPoint(x: rect.minX + r, y: rect.maxY))
        p.addArc(center: CGPoint(x: rect.minX + r, y: rect.maxY - r), radius: r,
                 startAngle: .degrees(90), endAngle: .degrees(180), clockwise: false)
        p.closeSubpath()
        return p
    }
}

struct IslandView: View {
    let viewModel: IslandViewModel

    var body: some View {
        let mode = viewModel.mode
        ZStack(alignment: .top) {
            IslandShape(bottomRadius: mode == .expanded ? 28 : 16)
                .fill(mode == .expanded
                      ? AnyShapeStyle(LinearGradient(colors: [.black, Color(white: 0.09)], startPoint: .top, endPoint: .bottom))
                      : AnyShapeStyle(Color.black))

            content(for: mode)
                .transition(.opacity)
                .id(mode)
        }
        .overlay(alignment: .bottom) {
            if mode == .expanded {
                IslandShape(bottomRadius: 28).stroke(Color.white.opacity(0.10), lineWidth: 0.5)
            }
        }
        .frame(width: viewModel.contentSize.width, height: viewModel.contentSize.height, alignment: .top)
        .clipShape(IslandShape(bottomRadius: mode == .expanded ? 28 : 16))
        .contentShape(Rectangle())
        .animation(Motion.content, value: mode)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .preferredColorScheme(.dark)
    }

    @ViewBuilder
    private func content(for mode: IslandMode) -> some View {
        switch mode {
        case .idle:
            Color.clear
        case .compact, .multiActivity:
            CompactActivityView(activities: viewModel.activities.activities, notch: viewModel.notch, nowPlaying: viewModel.nowPlaying)
        case .notification:
            if let notice = viewModel.notice { NoticeView(notice: notice, notch: viewModel.notch) }
        case .media:
            MediaBannerView(store: viewModel.nowPlaying, notch: viewModel.notch)
        case .expanded:
            ExpandedIslandView(viewModel: viewModel)
        }
    }
}

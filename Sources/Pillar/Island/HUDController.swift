import AppKit
import Observation
import PillarCore
import SwiftUI

@MainActor
@Observable
final class HUDModel {
    var notice: IslandNotice?
    var visible = false
}

/// Floating Liquid Glass pill for level HUDs (volume, battery). It lives in its own click-through
/// window below the notch, so it shows the wallpaper through the glass instead of sitting on the black island.
@MainActor
final class HUDController {
    private let model = HUDModel()
    private let panel: NSPanel
    private let settings: SettingsStore
    private var hideTask: Task<Void, Never>?

    static let size = CGSize(width: 360, height: 96)

    init(settings: SettingsStore) {
        self.settings = settings
        panel = NSPanel(contentRect: CGRect(origin: .zero, size: Self.size),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 2)
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.animationBehavior = .none
        let host = NSHostingView(rootView: HUDView(model: model))
        host.sizingOptions = []
        panel.contentView = host
    }

    func show(_ notice: IslandNotice) {
        guard let screen = DisplayResolver.screen(for: settings.settings.display) else { return }
        let notchHeight = DisplayResolver.notchSize(of: screen)?.height ?? IslandGeometry.virtualNotch.height
        let origin = CGPoint(x: screen.frame.midX - Self.size.width / 2,
                             y: screen.frame.maxY - notchHeight - Self.size.height + 6)
        panel.setFrameOrigin(origin)
        model.notice = notice
        panel.orderFrontRegardless()
        withAnimation(Motion.island) { model.visible = true }

        hideTask?.cancel()
        hideTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1.8))
            guard !Task.isCancelled, let self else { return }
            withAnimation(Motion.content) { self.model.visible = false }
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            self.panel.orderOut(nil)
        }
    }
}

struct HUDView: View {
    let model: HUDModel

    var body: some View {
        ZStack {
            if model.visible, let notice = model.notice {
                HStack(spacing: 14) {
                    Image(systemName: notice.systemImage)
                        .font(.system(size: 20, weight: .medium))
                        .symbolRenderingMode(.hierarchical)
                        .frame(width: 30)
                        .contentTransition(.symbolEffect(.replace))
                    VStack(alignment: .leading, spacing: 6) {
                        Text(L10n.tr(notice.title)).font(.system(size: 13, weight: .semibold))
                        if let level = notice.level { HUDGauge(level: level) }
                    }
                    if let level = notice.level {
                        Text(level, format: .percent.precision(.fractionLength(0)))
                            .font(.system(size: 13, weight: .medium).monospacedDigit())
                            .foregroundStyle(.secondary)
                            .frame(width: 44, alignment: .trailing)
                    }
                }
                .padding(.horizontal, 20)
                .frame(width: 320, height: 64)
                .glass(in: Capsule())
                .foregroundStyle(.primary)
                .transition(.scale(scale: 0.85, anchor: .top).combined(with: .opacity))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        .padding(.bottom, 12)
    }
}

private struct HUDGauge: View {
    let level: Double

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(.primary.opacity(0.18))
                Capsule().fill(.primary).frame(width: max(geo.size.width * level, 7))
                    .animation(Motion.content, value: level)
            }
        }
        .frame(height: 7)
        .accessibilityValue(Text(level, format: .percent.precision(.fractionLength(0))))
    }
}

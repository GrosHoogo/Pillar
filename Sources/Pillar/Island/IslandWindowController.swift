import AppKit
import PillarCore
import SwiftUI

/// Owns the island panel and keeps it pinned to the right display and size.
@MainActor
final class IslandWindowController {
    private let viewModel: IslandViewModel
    private let panel: IslandPanel
    private var clickMonitor: Any?
    private var screenObserver: NSObjectProtocol?

    init(viewModel: IslandViewModel) {
        self.viewModel = viewModel
        panel = IslandPanel(frame: CGRect(origin: .zero, size: viewModel.windowSize))
        let host = IslandHostingView(rootView: IslandView(viewModel: viewModel))
        host.onHoverChanged = { [weak viewModel] inside in viewModel?.pointerChanged(inside: inside) }
        host.onClick = { [weak viewModel] count in viewModel?.handleClick(count: count) }
        host.onSwipe = { [weak viewModel] in viewModel?.handleSwipe($0) }
        host.swipeThreshold = { [weak viewModel] in viewModel?.swipeThreshold }
        panel.contentView = host

        viewModel.onWindowSizeChanged = { [weak self] in self?.reposition() }

        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.screenParametersChanged() }
        }

        // Click outside collapses. Global monitors need no special permission for mouse-down.
        clickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak viewModel] _ in
            Task { @MainActor in viewModel?.collapse() }
        }
        viewModel.setKeyboardInput = { [weak panel] on in
            guard let panel else { return }
            panel.allowsKeyboardInput = on
            if on { panel.makeKey() } else if panel.isKeyWindow { panel.resignKey() }
        }
        screenParametersChanged()
        panel.orderFrontRegardless()
    }

    var panelContentView: NSView? { panel.contentView }

    /// Removes event monitors and hides the panel. Call before releasing the controller.
    func tearDown() {
        if let clickMonitor { NSEvent.removeMonitor(clickMonitor) }
        if let screenObserver { NotificationCenter.default.removeObserver(screenObserver) }
        clickMonitor = nil
        screenObserver = nil
        panel.orderOut(nil)
    }

    func screenParametersChanged() {
        guard let screen = DisplayResolver.screen(for: viewModel.settingsStore.settings.display) else { return }
        viewModel.setNotch(DisplayResolver.notchSize(of: screen))
        reposition()
    }

    func reposition() {
        guard let screen = DisplayResolver.screen(for: viewModel.settingsStore.settings.display) else { return }
        let frame = IslandGeometry.frame(
            for: viewModel.windowSize,
            in: screen.frame,
            horizontalOffset: CGFloat(viewModel.settingsStore.settings.horizontalOffset),
            topMargin: viewModel.topMargin)
        panel.setFrame(frame, display: true)
        panel.orderFrontRegardless()
    }
}

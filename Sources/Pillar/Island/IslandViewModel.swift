import AppKit
import Observation
import PillarCore
import SwiftUI

/// A transient banner shown in `.notification` mode.
struct IslandNotice: Equatable {
    let title: String
    let subtitle: String?
    let systemImage: String
}

/// Bridges the pure core (state machine, activities, settings) to the island UI and window.
@MainActor
@Observable
final class IslandViewModel {
    let activities: ActivityManager
    let settingsStore: SettingsStore

    private(set) var machine: IslandStateMachine
    private(set) var notch: CGSize?
    private(set) var notice: IslandNotice?

    /// Size the SwiftUI content animates to.
    private(set) var contentSize: CGSize
    /// Size of the hosting window: grows immediately, shrinks after the collapse animation.
    private(set) var windowSize: CGSize

    @ObservationIgnored var onWindowSizeChanged: (() -> Void)?
    @ObservationIgnored private var collapseTask: Task<Void, Never>?
    @ObservationIgnored private var shrinkTask: Task<Void, Never>?
    @ObservationIgnored private var transitionTask: Task<Void, Never>?
    @ObservationIgnored private var noticeTask: Task<Void, Never>?

    static let transitionDuration: Duration = .milliseconds(450)

    init(activities: ActivityManager, settingsStore: SettingsStore) {
        self.activities = activities
        self.settingsStore = settingsStore
        machine = IslandStateMachine(hoverExpands: settingsStore.settings.hoverToExpand)
        let size = IslandGeometry.size(for: .idle, notch: nil, scale: settingsStore.settings.sizeScale)
        contentSize = size
        windowSize = size
        activities.onChange = { [weak self] in
            guard let self else { return }
            self.send(.activityCountChanged(self.activities.count))
        }
    }

    var mode: IslandMode { machine.state.destination }
    var scale: CGFloat { CGFloat(settingsStore.settings.sizeScale) }

    func setNotch(_ notch: CGSize?) {
        self.notch = notch
        applyLayout(animated: false)
    }

    func settingsChanged() {
        machine.hoverExpands = settingsStore.settings.hoverToExpand
        syncState()
        applyLayout(animated: false)
    }

    // MARK: Input

    func pointerChanged(inside: Bool) {
        collapseTask?.cancel()
        if inside {
            send(.hoverChanged(true))
        } else {
            let delay = settingsStore.settings.autoCollapseDelay
            collapseTask = Task { [weak self] in
                try? await Task.sleep(for: .seconds(delay))
                guard !Task.isCancelled else { return }
                self?.send(.hoverChanged(false))
            }
        }
    }

    func toggleExpanded() { send(.toggleExpanded) }
    func collapse() { send(.collapse) }

    /// Presents a transient banner (used by feature modules such as notifications).
    func presentNotice(_ notice: IslandNotice, duration: Duration = .seconds(4)) {
        self.notice = notice
        send(.notificationPosted)
        noticeTask?.cancel()
        noticeTask = Task { [weak self] in
            try? await Task.sleep(for: duration)
            guard !Task.isCancelled else { return }
            self?.notice = nil
            self?.send(.notificationDismissed)
        }
    }

    // MARK: State plumbing

    private func send(_ event: IslandStateMachine.Event) {
        machine.send(event)
        syncState()
    }

    private func syncState() {
        applyLayout(animated: true)
        guard machine.state.isTransitioning else { return }
        transitionTask?.cancel()
        transitionTask = Task { [weak self] in
            try? await Task.sleep(for: Self.transitionDuration)
            guard !Task.isCancelled, let self else { return }
            self.machine.send(.transitionFinished)
            self.syncState()
        }
    }

    private func applyLayout(animated: Bool) {
        let target = IslandGeometry.size(for: mode, notch: notch, scale: scale)
        guard target != contentSize || target != windowSize else { return }
        shrinkTask?.cancel()

        let growsWindow = target.width > windowSize.width || target.height > windowSize.height
        if growsWindow {
            windowSize = CGSize(width: max(windowSize.width, target.width),
                                height: max(windowSize.height, target.height))
            onWindowSizeChanged?()
        }
        if animated { withAnimation(Motion.island) { contentSize = target } } else { contentSize = target }

        if windowSize != target {
            shrinkTask = Task { [weak self] in
                try? await Task.sleep(for: animated ? Self.transitionDuration + .milliseconds(80) : .zero)
                guard !Task.isCancelled, let self else { return }
                self.windowSize = IslandGeometry.size(for: self.mode, notch: self.notch, scale: self.scale)
                self.onWindowSizeChanged?()
            }
        }
    }
}

/// Shared animation curves; honors the system Reduce Motion preference.
enum Motion {
    static var island: Animation {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            ? .easeInOut(duration: 0.15)
            : .spring(response: 0.42, dampingFraction: 0.78)
    }
    static var content: Animation {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? .easeInOut(duration: 0.1) : .smooth(duration: 0.25)
    }
}

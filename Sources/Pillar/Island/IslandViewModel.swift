import AppKit
import Observation
import PillarCore
import SwiftUI

/// Bridges the pure core (state machine, activities, settings) to the island UI and window.
@MainActor
@Observable
final class IslandViewModel {
    let activities: ActivityManager
    let settingsStore: SettingsStore
    let nowPlaying: NowPlayingStore

    private(set) var machine: IslandStateMachine
    private(set) var notch: CGSize?
    private(set) var notice: IslandNotice?
    var tab: IslandTab = .home { didSet { if tab != oldValue { shortcutsChanged() } } }

    // Services used by the expanded dashboard; wired by the app delegate.
    let timers: TimerEngine
    let calendar = CalendarStore()
    let system = SystemStatsSampler()
    let weather = WeatherStore()
    let claudeUsage = ClaudeUsageLoader()
    /// When on, clicking outside no longer collapses the island.
    var keepOpen = false
    private(set) var micMuted: Bool?
    private(set) var outputMuted = false
    let clipboard: ClipboardStore
    var clipboardEnabled: () -> Bool = { false }
    var enableClipboard: () -> Void = {}
    /// Descriptors of every module, for the in-island Settings tab.
    var modules: [ModuleDescriptor] = []
    var setKeyboardInput: (Bool) -> Void = { _ in }
    var clipboardShortcuts: (Bool) -> Void = { _ in }
    var clipboardQuery = ""
    /// Observable mirror of whether the clipboard module is running (the closure above is not observable).
    private(set) var clipboardOn = false
    private(set) var lastCopiedID: UUID?
    @ObservationIgnored private var copiedTask: Task<Void, Never>?
    var copyClipboardItem: (ClipboardItem) -> Void = { _ in }
    var startTimer: (Int) -> Void = { _ in }
    var startFocus: () -> Void = {}
    var openPalette: () -> Void = {}
    var openSettings: () -> Void = {}

    /// Size the SwiftUI content animates to.
    private(set) var contentSize: CGSize
    /// Size of the hosting window: grows immediately, shrinks after the collapse animation.
    private(set) var windowSize: CGSize

    @ObservationIgnored var onWindowSizeChanged: (() -> Void)?
    @ObservationIgnored private var pointerInside = false
    /// Turns the global mouse-moved monitor on while the island is open (see the window controller).
    @ObservationIgnored var setPointerTracking: (Bool) -> Void = { _ in }
    @ObservationIgnored private var collapseTask: Task<Void, Never>?
    @ObservationIgnored private var shrinkTask: Task<Void, Never>?
    @ObservationIgnored private var transitionTask: Task<Void, Never>?
    @ObservationIgnored private var noticeTask: Task<Void, Never>?
    @ObservationIgnored private var mediaTask: Task<Void, Never>?

    static let transitionDuration: Duration = .milliseconds(420)

    init(activities: ActivityManager, settingsStore: SettingsStore, nowPlaying: NowPlayingStore,
         timers: TimerEngine, clipboard: ClipboardStore) {
        self.nowPlaying = nowPlaying
        self.timers = timers
        self.clipboard = clipboard
        self.activities = activities
        self.settingsStore = settingsStore
        machine = IslandStateMachine(hoverExpands: true)
        let size = IslandGeometry.size(for: .idle, notch: nil, scale: settingsStore.settings.sizeScale, style: .notch)
        contentSize = size
        windowSize = size
        nowPlaying.onAvailabilityChanged = { [weak self] in self?.send(.mediaAvailabilityChanged($0)) }
        nowPlaying.lyricsEnabled = { [weak settingsStore] in settingsStore?.settings.showLyrics == true }
        activities.onChange = { [weak self] in
            guard let self else { return }
            self.send(.activityCountChanged(self.activities.count))
        }
    }

    /// Silhouette in use, after resolving "Automatic" against the current display.
    var style: IslandGeometry.ResolvedStyle { IslandGeometry.resolve(settingsStore.settings.islandStyle, notch: notch) }
    var isPill: Bool { style == .pill }
    /// Factor the whole island is scaled by (the "Island Size" setting). The idle island on a physical
    /// notch always matches the hardware, so it is never scaled.
    var contentScale: CGFloat {
        if mode == .idle, !isPill, notch != nil { return 1 }
        return min(max(scale, 0.7), 1.5)
    }
    /// Notch used by the layouts, expressed in unscaled layout points so that after scaling it still
    /// matches the hardware (or the pill's own core).
    var layoutNotch: CGSize? {
        if isPill { return IslandGeometry.pillCore }
        return notch.map { CGSize(width: $0.width / contentScale, height: $0.height / contentScale) }
    }
    /// Gap between the top of the screen and the island.
    var topMargin: CGFloat { IslandGeometry.topMargin(style: style, notch: notch) }
    var theme: IslandTheme { settingsStore.settings.theme }
    /// Observable copy of the language code so every view re-renders when it changes.
    private(set) var languageCode = "en"

    var mode: IslandMode { machine.state.destination }
    var scale: CGFloat { CGFloat(settingsStore.settings.sizeScale) }

    func setNotch(_ notch: CGSize?) {
        self.notch = notch
        applyLayout(animated: false)
    }

    func settingsChanged() {
        languageCode = settingsStore.settings.language.resolvedCode()
        L10n.setLanguage(languageCode)
        nowPlaying.refreshLyricsSetting()
        syncState()
        applyLayout(animated: false)
    }

    // MARK: Input

    func pointerChanged(inside: Bool) {
        // Both the tracking area and the global mouse monitor report here; ignore repeats.
        guard inside != pointerInside else { return }
        pointerInside = inside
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

    /// Copies a clipboard item and flags it briefly so its row can confirm.
    func copy(_ item: ClipboardItem) {
        copyClipboardItem(item)
        lastCopiedID = item.id
        copiedTask?.cancel()
        copiedTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1.2))
            guard !Task.isCancelled else { return }
            self?.lastCopiedID = nil
        }
    }

    /// Copies the n-th visible clipboard row (0-based), as shown by the number badges.
    func copyClipboardRow(_ index: Int) {
        let rows = clipboard.results(matching: clipboardQuery)
        if rows.indices.contains(index) { copy(rows[index]) }
    }

    func shortcutsChanged() {
        clipboardShortcuts(mode == .expanded && tab == .clipboard && clipboardOn)
    }

    /// Call after modules were started or stopped.
    func modulesChanged() {
        clipboardOn = clipboardEnabled()
        shortcutsChanged()
    }

    func refreshQuickToggles() {
        micMuted = MicrophoneControl.isMuted()
        outputMuted = OutputVolume.read()?.muted ?? false
    }

    func toggleMicrophone() {
        guard let muted = micMuted else {
            presentNotice(IslandNotice(title: "This microphone can't be muted", systemImage: "mic.slash"))
            return
        }
        MicrophoneControl.setMuted(!muted)
        refreshQuickToggles()
    }

    func toggleOutputMute() {
        OutputVolume.setMuted(!outputMuted)
        refreshQuickToggles()
    }

    /// Opens the island on the Settings tab (used by the menu bar and the command palette).
    func showSettings() {
        tab = .settings
        expandIfNeeded()
    }

    func toggleExpanded() { send(.toggleExpanded) }
    func collapse() { if !keepOpen { send(.collapse) } }
    func forceCollapse() { keepOpen = false; send(.collapse) }
    // MARK: Onboarding

    private(set) var onboardingActive = false
    var onboardingStep = 0

    /// Opens the first-launch tour inside the island and keeps it open until it is finished.
    func startOnboarding() {
        onboardingStep = 0
        onboardingActive = true
        keepOpen = true
        expandIfNeeded()
    }

    func finishOnboarding() {
        onboardingActive = false
        keepOpen = false
        settingsStore.update { $0.onboardingCompleted = true }
        tab = .home
    }

    /// Smallest swipe travel that counts, or `nil` when no gesture is enabled for the current state.
    var swipeThreshold: Double? {
        let s = settingsStore.settings
        let any = s.swipeBetweenTabs || s.swipeToOpen || mode == .media
        return any ? s.gestureSensitivity.threshold : nil
    }

    /// Two-finger swipe over the island: switch tab, skip track, or open/close it.
    func handleSwipe(_ direction: SwipeRecognizer.Direction) {
        let s = settingsStore.settings
        switch (mode, direction) {
        case (.expanded, .left), (.expanded, .right):
            guard s.swipeBetweenTabs else { return }
            let tabs = IslandTab.allCases
            guard let i = tabs.firstIndex(of: tab) else { return }
            let j = direction == .left ? i + 1 : i - 1
            if tabs.indices.contains(j) { withAnimation(Motion.content) { tab = tabs[j] } }
        case (.media, .left):
            nowPlaying.send(.next)
        case (.media, .right):
            nowPlaying.send(.previous)
        case (.expanded, .up):
            // Scrollable tabs keep vertical swipes for scrolling.
            if s.swipeToOpen, tab != .clipboard, tab != .settings { collapse() }
        case (_, .down):
            if s.swipeToOpen, mode != .expanded { expandIfNeeded() }
        default:
            break
        }
    }

    /// Double-click opens the big island; it never toggles it closed (click outside does that).
    func expandIfNeeded() { if mode != .expanded { send(.toggleExpanded) } }

    /// Presents a transient banner (used by feature modules such as notifications).
    func presentNotice(_ notice: IslandNotice, duration: Duration = .seconds(2.5)) {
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

    /// Brief now-playing banner (artwork, progress, controls), shown when the track changes.
    func presentMediaBanner(duration: Duration = .seconds(5)) {
        send(.mediaPosted)
        mediaTask?.cancel()
        mediaTask = Task { [weak self] in
            try? await Task.sleep(for: duration)
            guard !Task.isCancelled else { return }
            self?.send(.mediaDismissed)
        }
    }

    // MARK: State plumbing

    private func send(_ event: IslandStateMachine.Event) {
        machine.send(event)
        syncState()
    }

    private func syncState() {
        shortcutsChanged()
        if mode != .expanded { setKeyboardInput(false); clipboardQuery = "" }
        if mode == .expanded {
            system.start(); calendar.reload(); weather.refreshIfNeeded(); claudeUsage.reloadIfStale()
            refreshQuickToggles()
        } else {
            system.stop()
        }
        setPointerTracking(mode != .idle)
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
        let target = IslandGeometry.size(for: mode, notch: notch, scale: scale, style: style)
        guard target != contentSize || target != windowSize else { return }
        shrinkTask?.cancel()

        let growsWindow = target.width > windowSize.width || target.height > windowSize.height
        if growsWindow {
            windowSize = CGSize(width: max(windowSize.width, target.width),
                                height: max(windowSize.height, target.height))
            onWindowSizeChanged?()
        }
        let collapsing = target.width < contentSize.width || target.height < contentSize.height
        if animated { withAnimation(collapsing ? Motion.collapse : Motion.island) { contentSize = target } } else { contentSize = target }

        if windowSize != target {
            shrinkTask = Task { [weak self] in
                try? await Task.sleep(for: animated ? Self.transitionDuration + .milliseconds(80) : .zero)
                guard !Task.isCancelled, let self else { return }
                self.windowSize = IslandGeometry.size(for: self.mode, notch: self.notch, scale: self.scale, style: self.style)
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
            : .spring(response: 0.52, dampingFraction: 0.82)
    }
    /// Closing is quicker than opening so the island gets out of the way promptly.
    static var collapse: Animation {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            ? .easeInOut(duration: 0.1)
            : .spring(response: 0.38, dampingFraction: 0.9)
    }
    static var content: Animation {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? .easeInOut(duration: 0.1) : .smooth(duration: 0.25)
    }
}

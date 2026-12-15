import AppKit
import PillarCore

/// Timers, stopwatch and Pomodoro. Each running timer is a live activity on the island.
@MainActor
final class TimerModule: NSObject, PillarModule, MenuContributing {
    let descriptor = ModuleDescriptor(
        id: "timers", name: "Timers & Pomodoro", systemImage: "timer",
        summary: "Countdowns, stopwatch and Pomodoro focus sessions shown as live activities.")

    private static let prefix = "timer."
    let engine: TimerEngine
    private let store = JSONFileStore<[TimerSession]>(name: "timer-history.json")
    private var context: ModuleContext?
    private var plan = PomodoroPlan()
    private var focusCompleted = 0

    override init() {
        engine = TimerEngine(history: JSONFileStore<[TimerSession]>(name: "timer-history.json").load() ?? [])
        super.init()
        engine.onHistoryChanged = { [store] history in try? store.save(history) }
    }

    func start(context: ModuleContext) {
        self.context = context
        engine.onTick = { [weak self] in self?.sync() }
        engine.onFinished = { [weak self] in self?.finished($0) }
        context.activities.registerActionHandler(prefix: Self.prefix) { [weak self] activityID, action in
            self?.handle(activityID: activityID, action: action)
        }
        sync()
    }

    func stop() {
        for t in engine.timers { engine.stop(id: t.id) }
        context?.activities.removeActionHandler(prefix: Self.prefix)
        engine.onTick = nil
        engine.onFinished = nil
        context = nil
    }

    // MARK: Island sync

    private func sync() {
        guard let context else { return }
        let date = Date()
        let live = Set(engine.timers.map { Self.prefix + $0.id })
        for a in context.activities.activities where a.id.hasPrefix(Self.prefix) && !live.contains(a.id) {
            context.activities.end(id: a.id)
        }
        for t in engine.timers {
            let remaining = t.remaining(at: date)
            let shown = remaining ?? t.elapsed(at: date)
            context.activities.upsert(Activity(
                id: Self.prefix + t.id, title: t.label,
                subtitle: Self.format(shown) + (t.isPaused ? " · " + L10n.tr("Paused") : ""),
                iconSystemName: icon(for: t.kind),
                progress: t.duration.map { t.elapsed(at: date) / $0 },
                priority: .high, state: t.isPaused ? .paused : .active,
                actions: [
                    ActivityAction(id: t.isPaused ? "resume" : "pause",
                                   title: t.isPaused ? "Resume" : "Pause",
                                   systemImage: t.isPaused ? "play.fill" : "pause.fill"),
                    ActivityAction(id: "stop", title: "Stop", systemImage: "xmark", isDestructive: true),
                ]))
        }
    }

    private func handle(activityID: String, action: String) {
        let id = String(activityID.dropFirst(Self.prefix.count))
        switch action {
        case "pause": engine.pause(id: id)
        case "resume": engine.resume(id: id)
        case "stop": engine.stop(id: id)
        default: break
        }
    }

    private func finished(_ t: PillarTimer) {
        NSSound(named: "Glass")?.play()
        context?.presentNotice(IslandNotice(title: L10n.tr("%@ finished", L10n.tr(t.label)), subtitle: Self.format(t.duration ?? 0),
                                            systemImage: "checkmark.circle.fill"))
        if t.kind == .pomodoroFocus {
            focusCompleted += 1
            let next = plan.nextBreak(completedFocusSessions: focusCompleted)
            engine.startCountdown(label: next.duration == plan.longBreak ? "Long break" : "Break",
                                  duration: next.duration, kind: .pomodoroBreak)
        }
    }

    private func icon(for kind: TimerKind) -> String {
        switch kind {
        case .countdown: "timer"
        case .stopwatch: "stopwatch"
        case .pomodoroFocus: "brain.head.profile"
        case .pomodoroBreak: "cup.and.saucer.fill"
        }
    }

    static func format(_ t: TimeInterval) -> String {
        let s = Int(t.rounded(.up))
        return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, (s / 60) % 60, s % 60)
                         : String(format: "%d:%02d", s / 60, s % 60)
    }

    // MARK: Menu

    func menuItems() -> [NSMenuItem] {
        let parent = NSMenuItem(title: L10n.tr("Timers"), action: nil, keyEquivalent: "")
        let menu = NSMenu()
        for minutes in [5, 10, 25, 45] {
            let item = NSMenuItem(title: L10n.tr("Start %lld minute timer", minutes), action: #selector(startPreset(_:)), keyEquivalent: "")
            item.target = self; item.tag = minutes
            menu.addItem(item)
        }
        menu.addItem(.separator())
        let pomo = NSMenuItem(title: L10n.tr("Start Pomodoro focus (25 min)"), action: #selector(startPomodoro), keyEquivalent: "")
        pomo.target = self; menu.addItem(pomo)
        let sw = NSMenuItem(title: L10n.tr("Start stopwatch"), action: #selector(startStopwatch), keyEquivalent: "")
        sw.target = self; menu.addItem(sw)
        let streak = engine.focusStreak()
        if streak > 0 {
            menu.addItem(.separator())
            menu.addItem(withTitle: L10n.tr(streak == 1 ? "Focus streak: %lld day" : "Focus streak: %lld days", streak), action: nil, keyEquivalent: "").isEnabled = false
        }
        parent.submenu = menu
        return [parent]
    }

    @objc private func startPreset(_ sender: NSMenuItem) {
        engine.startCountdown(label: "\(sender.tag) min timer", duration: TimeInterval(sender.tag * 60))
    }
    @objc private func startPomodoro() {
        engine.startCountdown(label: "Focus", duration: plan.focus, kind: .pomodoroFocus)
    }
    @objc private func startStopwatch() { engine.startStopwatch(label: "Stopwatch") }

    // For the command palette.
    func startCountdown(minutes: Int) { engine.startCountdown(label: "\(minutes) min timer", duration: TimeInterval(minutes * 60)) }
    func startFocus() { startPomodoro() }
}

import Foundation
import Observation

public enum TimerKind: String, Codable, Sendable { case countdown, stopwatch, pomodoroFocus, pomodoroBreak }

public struct PillarTimer: Identifiable, Equatable, Codable, Sendable {
    public let id: String
    public var label: String
    public var kind: TimerKind
    /// Total length for countdowns; `nil` for stopwatches.
    public var duration: TimeInterval?
    public let startedAt: Date
    /// Accumulated paused time, and the moment of the current pause (if paused).
    public var pausedTotal: TimeInterval = 0
    public var pausedAt: Date?

    public var isPaused: Bool { pausedAt != nil }

    public func elapsed(at date: Date) -> TimeInterval {
        let reference = pausedAt ?? date
        return max(reference.timeIntervalSince(startedAt) - pausedTotal, 0)
    }

    public func remaining(at date: Date) -> TimeInterval? {
        duration.map { max($0 - elapsed(at: date), 0) }
    }

    public func isFinished(at date: Date) -> Bool {
        guard let r = remaining(at: date) else { return false }
        return r <= 0
    }
}

public struct TimerSession: Identifiable, Equatable, Codable, Sendable {
    public let id: String
    public var label: String
    public var kind: TimerKind
    public var startedAt: Date
    public var seconds: TimeInterval
    public var completed: Bool
}

/// Wall-clock based timers: accuracy does not depend on the UI or on tick frequency.
/// A single one-second ticker runs only while at least one timer is running.
@MainActor
@Observable
public final class TimerEngine {
    public private(set) var timers: [PillarTimer] = []
    public private(set) var history: [TimerSession] = []

    @ObservationIgnored public var now: @Sendable () -> Date
    @ObservationIgnored public var onTick: (() -> Void)?
    @ObservationIgnored public var onFinished: ((PillarTimer) -> Void)?
    @ObservationIgnored public var onHistoryChanged: (([TimerSession]) -> Void)?
    @ObservationIgnored private var ticker: Task<Void, Never>?

    public static let historyLimit = 500

    public init(now: @escaping @Sendable () -> Date = { Date() }, history: [TimerSession] = []) {
        self.now = now
        self.history = history
    }

    deinit { ticker?.cancel() }

    @discardableResult
    public func startCountdown(label: String, duration: TimeInterval, kind: TimerKind = .countdown) -> PillarTimer {
        let t = PillarTimer(id: UUID().uuidString, label: label, kind: kind, duration: max(duration, 1), startedAt: now())
        timers.append(t)
        ensureTicker()
        onTick?()
        return t
    }

    @discardableResult
    public func startStopwatch(label: String) -> PillarTimer {
        let t = PillarTimer(id: UUID().uuidString, label: label, kind: .stopwatch, duration: nil, startedAt: now())
        timers.append(t)
        ensureTicker()
        onTick?()
        return t
    }

    public func pause(id: String) {
        guard let i = timers.firstIndex(where: { $0.id == id }), timers[i].pausedAt == nil else { return }
        timers[i].pausedAt = now()
        onTick?()
    }

    public func resume(id: String) {
        guard let i = timers.firstIndex(where: { $0.id == id }), let p = timers[i].pausedAt else { return }
        timers[i].pausedTotal += now().timeIntervalSince(p)
        timers[i].pausedAt = nil
        ensureTicker()
        onTick?()
    }

    /// Stops a timer and records it in history (`completed` is true only for finished countdowns).
    public func stop(id: String) {
        guard let i = timers.firstIndex(where: { $0.id == id }) else { return }
        record(timers.remove(at: i), completed: false)
        onTick?()
    }

    /// Processes timers that reached zero. Called by the ticker; exposed for deterministic tests.
    public func tick() {
        let date = now()
        let finished = timers.filter { !$0.isPaused && $0.isFinished(at: date) }
        for t in finished {
            timers.removeAll { $0.id == t.id }
            record(t, completed: true)
            onFinished?(t)
        }
        onTick?()
        if !timers.contains(where: { !$0.isPaused }) { ticker?.cancel(); ticker = nil }
    }

    public func clearHistory() {
        history.removeAll()
        onHistoryChanged?(history)
    }

    // MARK: Stats

    /// Number of consecutive days (ending today or yesterday) with at least one completed focus session.
    public func focusStreak(calendar: Calendar = .current) -> Int {
        let days = Set(history.filter { $0.completed && $0.kind == .pomodoroFocus }
            .map { calendar.startOfDay(for: $0.startedAt) })
        var day = calendar.startOfDay(for: now())
        if !days.contains(day) { day = calendar.date(byAdding: .day, value: -1, to: day)! }
        var streak = 0
        while days.contains(day) {
            streak += 1
            day = calendar.date(byAdding: .day, value: -1, to: day)!
        }
        return streak
    }

    // MARK: Internals

    private func record(_ t: PillarTimer, completed: Bool) {
        let date = now()
        let seconds = t.kind == .stopwatch || !completed ? t.elapsed(at: date) : (t.duration ?? t.elapsed(at: date))
        guard seconds >= 1 else { return }
        history.append(TimerSession(id: t.id, label: t.label, kind: t.kind, startedAt: t.startedAt,
                                    seconds: seconds, completed: completed))
        if history.count > Self.historyLimit { history.removeFirst(history.count - Self.historyLimit) }
        onHistoryChanged?(history)
    }

    private func ensureTicker() {
        guard ticker == nil else { return }
        ticker = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled else { return }
                self?.tick()
            }
        }
    }
}

/// Pomodoro cycle: focus → short break, with a long break every N focus sessions.
public struct PomodoroPlan: Equatable, Codable, Sendable {
    public var focus: TimeInterval = 25 * 60
    public var shortBreak: TimeInterval = 5 * 60
    public var longBreak: TimeInterval = 15 * 60
    public var sessionsBeforeLongBreak = 4

    public init() {}

    /// What follows after `completedFocusSessions` focus sessions have finished (≥ 1) and a focus just ended.
    public func nextBreak(completedFocusSessions: Int) -> (kind: TimerKind, duration: TimeInterval) {
        let long = completedFocusSessions > 0 && completedFocusSessions % sessionsBeforeLongBreak == 0
        return (.pomodoroBreak, long ? longBreak : shortBreak)
    }
}

import Foundation
import Observation

/// Owns the set of live activities. Activities coexist; ordering is by priority
/// (descending) then creation date (oldest first). Expiry is event-driven: a single
/// task sleeps until the nearest expiration instead of polling.
@MainActor
@Observable
public final class ActivityManager {
    public private(set) var activities: [Activity] = []

    /// Called after every mutation (used by the island to re-evaluate its state).
    @ObservationIgnored public var onChange: (() -> Void)?

    /// Routes user-triggered actions to the module that owns an activity (matched by id prefix).
    @ObservationIgnored private var actionHandlers: [(prefix: String, handler: (_ activityID: String, _ actionID: String) -> Void)] = []

    @ObservationIgnored private let now: @Sendable () -> Date
    @ObservationIgnored private var expiryTask: Task<Void, Never>?

    public init(now: @escaping @Sendable () -> Date = { Date() }) {
        self.now = now
    }

    deinit { expiryTask?.cancel() }

    public func registerActionHandler(prefix: String, _ handler: @escaping (_ activityID: String, _ actionID: String) -> Void) {
        actionHandlers.removeAll { $0.prefix == prefix }
        actionHandlers.append((prefix, handler))
    }

    public func removeActionHandler(prefix: String) {
        actionHandlers.removeAll { $0.prefix == prefix }
    }

    /// Dispatches an action tapped by the user. Returns `false` if nobody handles it.
    @discardableResult
    public func perform(actionID: String, on activityID: String) -> Bool {
        guard activity(id: activityID)?.actions.contains(where: { $0.id == actionID }) == true,
              let entry = actionHandlers.first(where: { activityID.hasPrefix($0.prefix) }) else { return false }
        entry.handler(activityID, actionID)
        return true
    }

    public var count: Int { activities.count }
    public var topActivity: Activity? { activities.first }

    public func activity(id: String) -> Activity? {
        activities.first { $0.id == id }
    }

    /// Inserts a new activity or replaces the one with the same identifier
    /// (keeping the original creation date for stable ordering).
    public func upsert(_ activity: Activity) {
        if let index = activities.firstIndex(where: { $0.id == activity.id }) {
            var replacement = activity
            if replacement.createdAt != activities[index].createdAt {
                replacement = Activity(
                    id: activity.id, title: activity.title, subtitle: activity.subtitle,
                    iconSystemName: activity.iconSystemName, progress: activity.progress,
                    priority: activity.priority, createdAt: activities[index].createdAt,
                    expiresAt: activity.expiresAt, state: activity.state, actions: activity.actions)
            }
            activities[index] = replacement
        } else {
            activities.append(activity)
        }
        didMutate()
    }

    /// Mutates an existing activity. Returns `false` if it does not exist.
    @discardableResult
    public func update(id: String, _ mutate: (inout Activity) -> Void) -> Bool {
        guard let index = activities.firstIndex(where: { $0.id == id }) else { return false }
        mutate(&activities[index])
        didMutate()
        return true
    }

    @discardableResult
    public func end(id: String) -> Bool {
        guard let index = activities.firstIndex(where: { $0.id == id }) else { return false }
        activities.remove(at: index)
        didMutate()
        return true
    }

    /// Removes activities whose expiration has passed.
    public func removeExpired() {
        let date = now()
        let before = activities.count
        activities.removeAll { $0.isExpired(at: date) }
        if activities.count != before { didMutate() } else { scheduleExpiry() }
    }

    private func didMutate() {
        activities.sort {
            if $0.priority != $1.priority { return $0.priority > $1.priority }
            return $0.createdAt < $1.createdAt
        }
        scheduleExpiry()
        onChange?()
    }

    private func scheduleExpiry() {
        expiryTask?.cancel()
        expiryTask = nil
        guard let next = activities.compactMap(\.expiresAt).min() else { return }
        let interval = max(next.timeIntervalSince(now()), 0)
        expiryTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(interval))
            guard !Task.isCancelled else { return }
            self?.removeExpired()
        }
    }
}

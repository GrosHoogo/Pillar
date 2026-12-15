import AppKit
import EventKit
import Observation

/// Today's remaining events via EventKit. Access is requested only when the user taps "Allow".
@MainActor
@Observable
final class CalendarStore {
    enum Access { case unknown, granted, denied }

    struct Event: Identifiable, Equatable {
        let id: String
        let title: String
        let start: Date
        let end: Date
        let isAllDay: Bool
        func isCurrent(at date: Date) -> Bool { start <= date && date < end && !isAllDay }
    }

    private(set) var access: Access = .unknown
    private(set) var events: [Event] = []

    @ObservationIgnored private let store = EKEventStore()
    @ObservationIgnored private var observer: NSObjectProtocol?

    init() { refreshAccess() }

    func refreshAccess() {
        switch EKEventStore.authorizationStatus(for: .event) {
        case .fullAccess: access = .granted; startObserving(); reload()
        case .notDetermined: access = .unknown
        default: access = .denied
        }
    }

    func requestAccess() {
        Task {
            _ = try? await store.requestFullAccessToEvents()
            refreshAccess()
        }
    }

    func reload() {
        #if DEBUG
        if debugLocked { return }
        #endif
        guard access == .granted else { return }
        let now = Date()
        let end = Calendar.current.date(byAdding: .day, value: 2, to: Calendar.current.startOfDay(for: now))!
        let predicate = store.predicateForEvents(withStart: now.addingTimeInterval(-3600), end: end, calendars: nil)
        events = store.events(matching: predicate)
            .filter { $0.endDate > now }
            .sorted { $0.startDate < $1.startDate }
            .prefix(6)
            .map { Event(id: $0.eventIdentifier ?? UUID().uuidString, title: $0.title ?? "Untitled",
                         start: $0.startDate, end: $0.endDate, isAllDay: $0.isAllDay) }
    }

    #if DEBUG
    /// Debug aid for README renders only: fake events, no EventKit access.
    func debugSet(events: [Event]) { access = .granted; self.events = events; debugLocked = true }
    @ObservationIgnored private var debugLocked = false
    #endif

    private func startObserving() {
        guard observer == nil else { return }
        observer = NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.reload() }
        }
    }
}

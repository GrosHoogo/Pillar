import CoreLocation
import Foundation
import Observation
import PillarCore

/// Weather for the dashboard. Strictly opt-in: it uses your approximate location (CoreLocation) and sends
/// coordinates rounded to ~1 km to open-meteo.com. Nothing runs until the user turns it on.
@MainActor
@Observable
final class WeatherStore: NSObject, CLLocationManagerDelegate {
    enum Phase: Equatable {
        case off, locating, loading
        case loaded(WeatherForecast, place: String?)
        case denied, failed
    }

    private(set) var phase: Phase = .off
    @ObservationIgnored var isEnabled: () -> Bool = { false }
    @ObservationIgnored var setEnabled: (Bool) -> Void = { _ in }

    @ObservationIgnored private let manager = CLLocationManager()
    @ObservationIgnored private var lastFetch: Date?
    @ObservationIgnored private var task: Task<Void, Never>?

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyReduced
    }

    /// User tapped "Enable weather".
    func enable() {
        setEnabled(true)
        lastFetch = nil
        refreshIfNeeded()
    }

    /// Called when the island opens; refreshes at most every 20 minutes.
    func refreshIfNeeded() {
        #if DEBUG
        if debugLocked { return }
        #endif
        guard isEnabled() else { phase = .off; return }
        if case .loaded = phase, let t = lastFetch, Date().timeIntervalSince(t) < 20 * 60 { return }
        guard phase != .locating, phase != .loading else { return }
        switch manager.authorizationStatus {
        case .notDetermined:
            phase = .locating
            manager.requestWhenInUseAuthorization()
        case .authorizedAlways, .authorizedWhenInUse:
            phase = .locating
            manager.requestLocation()
        default:
            phase = .denied
        }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in
            guard self.isEnabled(), !self.isLocked else { return }
            switch status {
            case .authorizedAlways, .authorizedWhenInUse: self.phase = .locating; self.manager.requestLocation()
            case .denied, .restricted: self.phase = .denied
            default: break
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        Task { @MainActor in self.fetch(location) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in if !self.isLocked { self.phase = .failed } }
    }

    private var isLocked: Bool {
        #if DEBUG
        debugLocked
        #else
        false
        #endif
    }

    private func fetch(_ location: CLLocation) {
        guard !isLocked else { return }
        let fahrenheit = Locale.current.measurementSystem == .us
        guard let url = OpenMeteo.url(latitude: location.coordinate.latitude, longitude: location.coordinate.longitude,
                                      fahrenheit: fahrenheit) else { phase = .failed; return }
        phase = .loading
        task?.cancel()
        task = Task { [weak self] in
            var request = URLRequest(url: url)
            request.timeoutInterval = 15
            let data = try? await URLSession.shared.data(for: request).0
            let place = try? await CLGeocoder().reverseGeocodeLocation(location).first?.locality
            guard !Task.isCancelled, let self, !self.isLocked else { return }
            if let data, let forecast = OpenMeteo.parse(data) {
                self.phase = .loaded(forecast, place: place)
                self.lastFetch = Date()
            } else {
                self.phase = .failed
            }
        }
    }

    #if DEBUG
    /// Debug aid for offscreen layout snapshots only.
    func debugShow(_ forecast: WeatherForecast, place: String) { phase = .loaded(forecast, place: place); debugLocked = true }
    @ObservationIgnored private var debugLocked = false
    #endif
}

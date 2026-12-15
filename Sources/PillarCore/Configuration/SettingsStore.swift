import Foundation
import Observation

/// Persists `PillarSettings` as JSON in `UserDefaults`.
@MainActor
@Observable
public final class SettingsStore {
    public private(set) var settings: PillarSettings

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let key: String
    @ObservationIgnored public var onChange: ((PillarSettings) -> Void)?

    public init(defaults: UserDefaults = .standard, key: String = "pillar.settings.v1") {
        self.defaults = defaults
        self.key = key
        if let data = defaults.data(forKey: key),
           let decoded = try? JSONDecoder().decode(PillarSettings.self, from: data) {
            settings = decoded
        } else {
            settings = PillarSettings()
        }
    }

    public func update(_ mutate: (inout PillarSettings) -> Void) {
        var copy = settings
        mutate(&copy)
        guard copy != settings else { return }
        settings = copy
        if let data = try? JSONEncoder().encode(copy) { defaults.set(data, forKey: key) }
        onChange?(copy)
    }

    public func reset() {
        defaults.removeObject(forKey: key)
        settings = PillarSettings()
        onChange?(settings)
    }
}

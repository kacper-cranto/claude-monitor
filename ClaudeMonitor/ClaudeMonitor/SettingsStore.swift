import Foundation
import Observation

/// User-tunowalne ustawienia appki. Trzymane w UserDefaults, eksponowane jako
/// `@Observable` żeby UI i polling task reagowały na zmiany.
@Observable
final class SettingsStore {
    static let shared = SettingsStore()

    static let minIntervalMinutes = 1
    static let maxIntervalMinutes = 60
    static let defaultIntervalMinutes = 15

    private let intervalKey = "refresh_interval_minutes_v1"
    private let defaults: UserDefaults

    var refreshIntervalMinutes: Int {
        didSet {
            let clamped = min(max(refreshIntervalMinutes, Self.minIntervalMinutes), Self.maxIntervalMinutes)
            if clamped != refreshIntervalMinutes {
                refreshIntervalMinutes = clamped
                return
            }
            defaults.set(refreshIntervalMinutes, forKey: intervalKey)
        }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let stored = defaults.integer(forKey: intervalKey)
        if stored >= Self.minIntervalMinutes, stored <= Self.maxIntervalMinutes {
            self.refreshIntervalMinutes = stored
        } else {
            self.refreshIntervalMinutes = Self.defaultIntervalMinutes
        }
    }
}

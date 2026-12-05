import Foundation

/// Reads and writes `LockSettings` in the App Group, where the extensions can see them.
enum SettingsStore {
    private static let key = "lockSettings"
    private static var defaults: UserDefaults { .appGroup }

    static func load() -> LockSettings {
        guard let data = defaults.data(forKey: key),
              let settings = try? JSONDecoder().decode(LockSettings.self, from: data)
        else { return LockSettings() }
        return settings
    }

    static func save(_ settings: LockSettings) {
        guard let data = try? JSONEncoder().encode(settings) else { return }
        defaults.set(data, forKey: key)
    }

    /// Saves only the fields the user edits in the app, so a stale in-app copy can't
    /// overwrite emergency state written by the extensions.
    @discardableResult
    static func saveUserSettings(from edited: LockSettings) -> LockSettings {
        var settings = load()
        settings.selection = edited.selection
        settings.windows = edited.windows
        settings.isEnabled = edited.isEnabled
        settings.emergencyMinutes = edited.emergencyMinutes
        settings.emergenciesPerDay = edited.emergenciesPerDay
        settings.nfcKeys = edited.nfcKeys
        save(settings)
        return settings
    }
}

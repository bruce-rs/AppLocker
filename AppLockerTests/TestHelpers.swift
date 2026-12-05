import Foundation
@testable import AppLocker

/// Today at the given time.
nonisolated func today(_ hour: Int, _ minute: Int = 0) -> Date {
    Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: .now)!
}

/// Minutes since midnight, e.g. `minutes(12, 30)` is 750.
nonisolated func minutes(_ hour: Int, _ minute: Int = 0) -> Int {
    hour * 60 + minute
}

extension LockSettings {
    /// Blocking on, with the given windows (by default 12:00–13:30 and 19:00–20:30).
    static func enabled(windows: [AllowedWindow]? = nil) -> LockSettings {
        var settings = LockSettings()
        settings.isEnabled = true
        if let windows { settings.windows = windows }
        return settings
    }
}

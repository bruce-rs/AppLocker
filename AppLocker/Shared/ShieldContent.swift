import Foundation

/// The text on the block screen, kept here so it can be tested without the shield extension.
struct ShieldContent: Equatable {
    let title: String
    let subtitle: String
    /// nil hides the Emergency button.
    let emergencyButton: String?

    init(appName: String?, settings: LockSettings, at date: Date = .now) {
        title = "\(appName ?? "This app") is locked"
        subtitle = Blocker.nextUnlock(settings, from: date).map { "Available again at \($0)." } ?? "No allowed windows set."
        emergencyButton = settings.emergencyAvailable
            ? "Emergency: \(settings.emergencyMinutes) min (\(settings.emergenciesLeftToday) left)"
            : nil
    }
}

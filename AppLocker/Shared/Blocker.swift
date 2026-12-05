import Foundation
import FamilyControls
import ManagedSettings
import DeviceActivity

/// Applies and removes the shield, and registers the schedules that do so on time.
enum Blocker {
    static let store = ManagedSettingsStore(named: .appLocker)

    // MARK: Shield

    static func shield(_ settings: LockSettings) {
        let selection = settings.selection
        store.shield.applications = selection.applicationTokens.isEmpty ? nil : selection.applicationTokens
        store.shield.applicationCategories = selection.categoryTokens.isEmpty ? nil : .specific(selection.categoryTokens)
        store.shield.webDomains = selection.webDomainTokens.isEmpty ? nil : selection.webDomainTokens
    }

    static func unshield() {
        store.clearAllSettings()
    }

    /// Puts the shield in the correct state for `date`.
    static func reconcile(_ settings: LockSettings = SettingsStore.load(), at date: Date = .now) {
        if settings.isEnabled && settings.hasSelection && !isAllowed(settings, at: date) {
            shield(settings)
        } else {
            unshield()
        }
    }

    // MARK: Time

    static func minuteOfDay(_ date: Date) -> Int {
        let components = Calendar.current.dateComponents([.hour, .minute], from: date)
        return (components.hour ?? 0) * 60 + (components.minute ?? 0)
    }

    static func currentWindow(_ settings: LockSettings, at date: Date = .now, excluding index: Int? = nil) -> AllowedWindow? {
        let minute = minuteOfDay(date)
        return settings.windows.enumerated()
            .first { $0.offset != index && $0.element.isValid && $0.element.contains(minute) }?
            .element
    }

    static func isAllowed(_ settings: LockSettings, at date: Date = .now, excluding index: Int? = nil) -> Bool {
        if let until = settings.emergencyUntil, until > date { return true }
        return currentWindow(settings, at: date, excluding: index) != nil
    }

    /// The allowed window that starts next after `date`.
    static func nextWindow(_ settings: LockSettings, from date: Date = .now) -> AllowedWindow? {
        let minute = minuteOfDay(date)
        return settings.validWindows.min { $0.minutesUntilStart(from: minute) < $1.minutesUntilStart(from: minute) }
    }

    /// Start time of the next allowed window, e.g. "19:00".
    static func nextUnlock(_ settings: LockSettings, from date: Date = .now) -> String? {
        nextWindow(settings, from: date).map { AllowedWindow.format($0.start) }
    }

    // MARK: Schedules

    /// Registers one repeating DeviceActivity schedule per allowed window.
    ///
    /// Called whenever the app comes to the foreground, not only when settings change: iOS can drop
    /// the schedules (e.g. when moving to a new phone), and then nothing locks or unlocks on time.
    static func startMonitoring(_ settings: LockSettings) throws {
        let center = DeviceActivityCenter()
        let registered = Set(center.activities.filter { $0.windowIndex != nil })
        if settings.isEnabled {
            logScheduleState(settings, registered: registered)
        }

        center.stopMonitoring(Array(registered))
        guard settings.isEnabled else { return }

        for (index, window) in settings.windows.enumerated() where window.isValid {
            let schedule = DeviceActivitySchedule(
                intervalStart: DateComponents(hour: window.start / 60, minute: window.start % 60),
                intervalEnd: DateComponents(hour: window.end / 60, minute: window.end % 60),
                repeats: true
            )
            try center.startMonitoring(.allowed(index), during: schedule)
        }
    }

    private static func logScheduleState(_ settings: LockSettings, registered: Set<DeviceActivityName>) {
        let expected = Set(settings.windows.indices.filter { settings.windows[$0].isValid }.map { DeviceActivityName.allowed($0) })
        let missing = expected.subtracting(registered)
        if !missing.isEmpty {
            DebugLog.add("Schedules missing, registering again: \(describe(missing))")
        } else {
            #if DEBUG
            DebugLog.add("Schedules OK: \(describe(registered))")
            #endif
        }
    }

    private static func describe(_ activities: Set<DeviceActivityName>) -> String {
        activities.map(\.rawValue).sorted().joined(separator: ", ")
    }
}

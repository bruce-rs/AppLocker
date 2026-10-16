import Foundation
import FamilyControls
import ManagedSettings
import DeviceActivity

// Shared by the app and all three extensions (tick every target in Target Membership).
// Must match the App Group added to every target in Signing & Capabilities.
let appGroupID = "group.pub.brs.applocker"

extension ManagedSettingsStore.Name {
    static let appLocker = Self("appLocker")
}

extension DeviceActivityName {
    static let emergency = Self("emergency")
    static func allowed(_ index: Int) -> Self { Self("allowed-\(index)") }

    var windowIndex: Int? {
        rawValue.hasPrefix("allowed-") ? Int(rawValue.dropFirst("allowed-".count)) : nil
    }
}

// MARK: - Model

/// A daily time range during which the locked apps are usable. Minutes since midnight.
struct AllowedWindow: Codable, Identifiable, Hashable {
    var id = UUID()
    var start: Int
    var end: Int

    /// DeviceActivity rejects schedules shorter than 15 minutes.
    static let minimumMinutes = 15

    var durationMinutes: Int { (end - start + 1440) % 1440 }
    var isValid: Bool { durationMinutes >= Self.minimumMinutes }
    var label: String { "\(Self.format(start)) – \(Self.format(end))" }

    func contains(_ minute: Int) -> Bool {
        start <= end ? (start..<end).contains(minute) : (minute >= start || minute < end)
    }

    static func format(_ minutes: Int) -> String {
        String(format: "%02d:%02d", minutes / 60, minutes % 60)
    }
}

struct LockSettings: Codable, Equatable {
    var selection = FamilyActivitySelection()
    var windows: [AllowedWindow] = [
        AllowedWindow(start: 12 * 60, end: 13 * 60 + 30),
        AllowedWindow(start: 19 * 60, end: 20 * 60 + 30),
    ]
    var isEnabled = false
    var emergencyUntil: Date?
    var lastEmergency: Date?

    static let emergencyMinutes = 15

    var emergencyAvailable: Bool {
        guard let lastEmergency else { return true }
        return !Calendar.current.isDateInToday(lastEmergency)
    }

    var hasSelection: Bool {
        !selection.applicationTokens.isEmpty || !selection.categoryTokens.isEmpty || !selection.webDomainTokens.isEmpty
    }
}

enum SettingsStore {
    private static let key = "lockSettings"
    private static let defaults = UserDefaults(suiteName: appGroupID)!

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
}

// MARK: - Blocking logic

enum Blocker {
    static let store = ManagedSettingsStore(named: .appLocker)

    static func shield(_ settings: LockSettings) {
        let selection = settings.selection
        store.shield.applications = selection.applicationTokens.isEmpty ? nil : selection.applicationTokens
        store.shield.applicationCategories = selection.categoryTokens.isEmpty ? nil : .specific(selection.categoryTokens)
        store.shield.webDomains = selection.webDomainTokens.isEmpty ? nil : selection.webDomainTokens
    }

    static func unshield() {
        store.clearAllSettings()
    }

    static func minuteOfDay(_ date: Date) -> Int {
        let c = Calendar.current.dateComponents([.hour, .minute], from: date)
        return (c.hour ?? 0) * 60 + (c.minute ?? 0)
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

    /// Puts the shield in the correct state for `date`.
    static func reconcile(_ settings: LockSettings = SettingsStore.load(), at date: Date = .now) {
        if settings.isEnabled && settings.hasSelection && !isAllowed(settings, at: date) {
            shield(settings)
        } else {
            unshield()
        }
    }

    /// Start time of the next allowed window, e.g. "19:00".
    static func nextUnlock(_ settings: LockSettings, from date: Date = .now) -> String? {
        let minute = minuteOfDay(date)
        return settings.windows
            .filter(\.isValid)
            .min { ($0.start - minute + 1440) % 1440 < ($1.start - minute + 1440) % 1440 }
            .map { AllowedWindow.format($0.start) }
    }

    /// Registers one repeating DeviceActivity schedule per allowed window.
    static func startMonitoring(_ settings: LockSettings) throws {
        let center = DeviceActivityCenter()
        center.stopMonitoring(center.activities.filter { $0.windowIndex != nil })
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

    /// Unlocks for 15 minutes, once per day. Called from the shield's secondary button.
    @discardableResult
    static func startEmergency(now: Date = .now) -> Bool {
        var settings = SettingsStore.load()
        guard settings.isEnabled, settings.emergencyAvailable else { return false }

        let until = now.addingTimeInterval(TimeInterval(LockSettings.emergencyMinutes * 60))
        let components: Set<Calendar.Component> = [.year, .month, .day, .hour, .minute, .second]
        let schedule = DeviceActivitySchedule(
            intervalStart: Calendar.current.dateComponents(components, from: now),
            intervalEnd: Calendar.current.dateComponents(components, from: until),
            repeats: false
        )

        let center = DeviceActivityCenter()
        center.stopMonitoring([.emergency])
        // Without a registered end event the shield would never come back, so bail out on failure.
        guard (try? center.startMonitoring(.emergency, during: schedule)) != nil else { return false }

        settings.emergencyUntil = until
        settings.lastEmergency = now
        SettingsStore.save(settings)
        unshield()
        return true
    }
}

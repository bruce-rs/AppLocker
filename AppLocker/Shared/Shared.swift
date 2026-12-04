import Foundation
import OSLog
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

extension DeviceActivityEvent.Name {
    /// Fires once the locked apps have been used for `minutes` during an emergency.
    static func emergencyUsage(_ minutes: Int) -> Self { Self("emergency-\(minutes)") }

    var emergencyMinutes: Int? {
        rawValue.hasPrefix("emergency-") ? Int(rawValue.dropFirst("emergency-".count)) : nil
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

    /// Registered NFC tags. While blocking is on, scanning any of them is required to turn it off
    /// or to change settings.
    var nfcKeys: [NFCKey] = []
    static let maxNFCKeys = 5

    /// Minutes of actual use one emergency unlock grants.
    var emergencyMinutes = 15
    var emergenciesPerDay = 1

    /// Set while an emergency is running. `emergencyUntil` is the wall-clock cap.
    var emergencyStartedAt: Date?
    var emergencyUntil: Date?

    var lastEmergency: Date?
    var emergenciesUsedOnLastDay = 0

    static let emergencyMinutesRange = 1...60
    static let emergenciesPerDayRange = 0...10

    init() {}

    var emergenciesUsedToday: Int {
        guard let lastEmergency, Calendar.current.isDateInToday(lastEmergency) else { return 0 }
        return emergenciesUsedOnLastDay
    }

    var emergenciesLeftToday: Int { max(0, emergenciesPerDay - emergenciesUsedToday) }
    var emergencyAvailable: Bool { emergenciesLeftToday > 0 }

    var hasSelection: Bool {
        !selection.applicationTokens.isEmpty || !selection.categoryTokens.isEmpty || !selection.webDomainTokens.isEmpty
    }

    // Tolerates settings saved by older versions that lack newer keys.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = LockSettings()
        selection = try c.decodeIfPresent(FamilyActivitySelection.self, forKey: .selection) ?? defaults.selection
        windows = try c.decodeIfPresent([AllowedWindow].self, forKey: .windows) ?? defaults.windows
        isEnabled = try c.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? defaults.isEnabled
        nfcKeys = try c.decodeIfPresent([NFCKey].self, forKey: .nfcKeys)
            ?? (try decoder.container(keyedBy: LegacyKeys.self).decodeIfPresent(String.self, forKey: .nfcKeyHash))
                .map { [NFCKey(name: "Tag 1", hash: $0)] }
            ?? []
        emergencyMinutes = try c.decodeIfPresent(Int.self, forKey: .emergencyMinutes) ?? defaults.emergencyMinutes
        emergenciesPerDay = try c.decodeIfPresent(Int.self, forKey: .emergenciesPerDay) ?? defaults.emergenciesPerDay
        emergencyStartedAt = try c.decodeIfPresent(Date.self, forKey: .emergencyStartedAt)
        emergencyUntil = try c.decodeIfPresent(Date.self, forKey: .emergencyUntil)
        lastEmergency = try c.decodeIfPresent(Date.self, forKey: .lastEmergency)
        emergenciesUsedOnLastDay = try c.decodeIfPresent(Int.self, forKey: .emergenciesUsedOnLastDay)
            ?? (lastEmergency == nil ? 0 : 1)
    }

    /// Keys from older versions, read only for migration.
    private enum LegacyKeys: String, CodingKey {
        case nfcKeyHash
    }
}

struct NFCKey: Codable, Identifiable, Hashable {
    var id = UUID()
    var name: String
    /// SHA-256 of the tag's hardware ID.
    var hash: String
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

/// Small log shared through the App Group so extension activity is visible in the app.
enum DebugLog {
    private static let key = "debugLog"
    private static let maxEntries = 100
    private static let defaults = UserDefaults(suiteName: appGroupID)!
    private static let logger = Logger(subsystem: "pub.brs.applocker", category: "AppLocker")

    static func add(_ message: String) {
        logger.log("\(message, privacy: .public)")
        let line = "\(Date.now.formatted(date: .omitted, time: .standard))  \(message)"
        // Must be an Array: an ArraySlice isn't a property-list type and crashes UserDefaults.
        defaults.set(Array((entries() + [line]).suffix(maxEntries)), forKey: key)
    }

    static func entries() -> [String] {
        defaults.stringArray(forKey: key) ?? []
    }

    static func clear() {
        defaults.removeObject(forKey: key)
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
    ///
    /// Called whenever the app comes to the foreground, not only when settings change: iOS can drop
    /// the schedules (e.g. when moving to a new phone), and then nothing locks or unlocks on time.
    static func startMonitoring(_ settings: LockSettings) throws {
        let center = DeviceActivityCenter()
        let registered = Set(center.activities.filter { $0.windowIndex != nil })

        if settings.isEnabled {
            let expected = Set(settings.windows.enumerated().filter { $0.element.isValid }.map { DeviceActivityName.allowed($0.offset) })
            let missing = expected.subtracting(registered)
            if !missing.isEmpty {
                DebugLog.add("Schedules missing, registering again: \(missing.map(\.rawValue).sorted().joined(separator: ", "))")
            } else {
                #if DEBUG
                DebugLog.add("Schedules OK: \(registered.map(\.rawValue).sorted().joined(separator: ", "))")
                #endif
            }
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

    /// How much wall-clock time may pass beyond actual usage before we assume the user left the app.
    static let leaveTolerance: TimeInterval = 45

    /// Unlocks for at most `emergencyMinutes`. Called from the shield's secondary button.
    ///
    /// The emergency always ends `emergencyMinutes` after it starts: schedules must be at least
    /// 15 minutes long, so shorter emergencies end on the schedule's `warningTime` callback.
    ///
    /// iOS doesn't report when the user leaves an app, so we also register a usage event per minute.
    /// When one fires and more wall-clock time has passed than minutes used, the user left and
    /// came back: the emergency ends early and the shield returns (see `handleEmergencyUsage`).
    @discardableResult
    static func startEmergency(now: Date = .now) -> Bool {
        var settings = SettingsStore.load()
        guard settings.isEnabled, settings.emergencyAvailable else {
            DebugLog.add("Emergency refused (enabled: \(settings.isEnabled), left: \(settings.emergenciesLeftToday))")
            return false
        }

        let minutes = settings.emergencyMinutes
        let intervalMinutes = max(minutes, AllowedWindow.minimumMinutes)
        let intervalEnd = now.addingTimeInterval(TimeInterval(intervalMinutes * 60))
        let components: Set<Calendar.Component> = [.year, .month, .day, .hour, .minute, .second]
        let schedule = DeviceActivitySchedule(
            intervalStart: Calendar.current.dateComponents(components, from: now),
            intervalEnd: Calendar.current.dateComponents(components, from: intervalEnd),
            repeats: false,
            warningTime: intervalMinutes > minutes ? DateComponents(minute: intervalMinutes - minutes) : nil
        )

        let selection = settings.selection
        let events = Dictionary(uniqueKeysWithValues: (1...minutes).map { minute in
            (DeviceActivityEvent.Name.emergencyUsage(minute), DeviceActivityEvent(
                applications: selection.applicationTokens,
                categories: selection.categoryTokens,
                webDomains: selection.webDomainTokens,
                threshold: DateComponents(minute: minute),
                includesPastActivity: false
            ))
        })

        let center = DeviceActivityCenter()
        center.stopMonitoring([.emergency])
        // Without a registered end event the shield would never come back, so bail out on failure.
        do {
            try center.startMonitoring(.emergency, during: schedule, events: events)
        } catch {
            DebugLog.add("Emergency failed to schedule: \(error.localizedDescription)")
            return false
        }

        settings.emergenciesUsedOnLastDay = settings.emergenciesUsedToday + 1
        settings.lastEmergency = now
        settings.emergencyStartedAt = now
        settings.emergencyUntil = now.addingTimeInterval(TimeInterval(minutes * 60))
        SettingsStore.save(settings)
        unshield()
        DebugLog.add("Emergency started: \(minutes) min, \(settings.emergenciesLeftToday) left today")
        return true
    }

    /// Called each time another minute of use has been reached during an emergency.
    static func handleEmergencyUsage(minutesUsed: Int, now: Date = .now) {
        let settings = SettingsStore.load()
        guard let startedAt = settings.emergencyStartedAt else {
            DebugLog.add("Usage \(minutesUsed) min ignored: no emergency running")
            return
        }

        let idleTime = now.timeIntervalSince(startedAt) - TimeInterval(minutesUsed * 60)
        DebugLog.add("Usage \(minutesUsed) min, idle \(Int(idleTime))s")
        if minutesUsed >= settings.emergencyMinutes {
            endEmergency(reason: "all minutes used")
        } else if idleTime > leaveTolerance {
            endEmergency(reason: "app was left")
        }
    }

    static func endEmergency(reason: String) {
        DebugLog.add("Emergency ended: \(reason)")
        var settings = SettingsStore.load()
        settings.emergencyStartedAt = nil
        settings.emergencyUntil = nil
        SettingsStore.save(settings)
        DeviceActivityCenter().stopMonitoring([.emergency])
        reconcile(settings)
        DebugLog.add(isAllowed(settings) ? "Shield stays off (allowed window)" : "Shield is back on")
    }

    /// Ends any running emergency and resets today's count. Length and per-day settings are kept.
    static func resetEmergencies() {
        var settings = SettingsStore.load()
        settings.emergencyStartedAt = nil
        settings.emergencyUntil = nil
        settings.lastEmergency = nil
        settings.emergenciesUsedOnLastDay = 0
        SettingsStore.save(settings)
        DebugLog.add("Emergency unlocks reset")
        DeviceActivityCenter().stopMonitoring([.emergency])
        reconcile(settings)
    }
}

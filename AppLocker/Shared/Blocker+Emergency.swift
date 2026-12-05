import Foundation
import DeviceActivity

extension Blocker {
    /// Unlocks all locked apps for `emergencyMinutes`. Called from the shield's secondary button.
    ///
    /// The apps stay unlocked for the whole time, even after leaving them. Schedules must be at
    /// least 15 minutes long, so shorter emergencies end on the schedule's `warningTime` callback.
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

        let center = DeviceActivityCenter()
        center.stopMonitoring([.emergency])
        // Without a registered end event the shield would never come back, so bail out on failure.
        do {
            try center.startMonitoring(.emergency, during: schedule)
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

import DeviceActivity
import ManagedSettings

/// Woken by the system at the start/end of each scheduled window, even when the app isn't running.
class DeviceActivityMonitorExtension: DeviceActivityMonitor {
    override func intervalDidStart(for activity: DeviceActivityName) {
        super.intervalDidStart(for: activity)
        DebugLog.add("Interval started: \(activity.rawValue)")

        guard activity.windowIndex != nil, SettingsStore.load().isEnabled else { return }
        Blocker.unshield()
    }

    override func intervalDidEnd(for activity: DeviceActivityName) {
        super.intervalDidEnd(for: activity)
        DebugLog.add("Interval ended: \(activity.rawValue)")

        let settings = SettingsStore.load()
        guard settings.isEnabled else { return }

        if activity == .emergency {
            if settings.emergencyStartedAt != nil {
                Blocker.endEmergency(reason: "time limit")
            }
        } else if let index = activity.windowIndex {
            // Ignore the window that just ended: the callback can fire a few seconds early.
            if !Blocker.isAllowed(settings, excluding: index) {
                Blocker.shield(settings)
            }
        }
    }

    /// For emergencies shorter than 15 minutes, this fires when the emergency's length is up.
    override func intervalWillEndWarning(for activity: DeviceActivityName) {
        super.intervalWillEndWarning(for: activity)
        DebugLog.add("Interval warning: \(activity.rawValue)")

        guard activity == .emergency, SettingsStore.load().emergencyStartedAt != nil else { return }
        Blocker.endEmergency(reason: "time limit")
    }

    override func eventDidReachThreshold(_ event: DeviceActivityEvent.Name, activity: DeviceActivityName) {
        super.eventDidReachThreshold(event, activity: activity)

        guard activity == .emergency, let minutes = event.emergencyMinutes else { return }
        Blocker.handleEmergencyUsage(minutesUsed: minutes)
    }
}

import DeviceActivity
import ManagedSettings

/// Woken by the system at the start/end of each scheduled window, even when the app isn't running.
class DeviceActivityMonitorExtension: DeviceActivityMonitor {
    override func intervalDidStart(for activity: DeviceActivityName) {
        super.intervalDidStart(for: activity)

        guard activity.windowIndex != nil, SettingsStore.load().isEnabled else { return }
        Blocker.unshield()
    }

    override func intervalDidEnd(for activity: DeviceActivityName) {
        super.intervalDidEnd(for: activity)

        var settings = SettingsStore.load()
        guard settings.isEnabled else { return }

        if activity == .emergency {
            settings.emergencyUntil = nil
            SettingsStore.save(settings)
            Blocker.reconcile(settings)
        } else if let index = activity.windowIndex {
            // Ignore the window that just ended: the callback can fire a few seconds early.
            if !Blocker.isAllowed(settings, excluding: index) {
                Blocker.shield(settings)
            }
        }
    }
}

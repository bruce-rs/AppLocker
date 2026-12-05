import DeviceActivity
import ManagedSettings

/// Woken by the system at the start/end of each scheduled window, even when the app isn't running.
/// The decisions are in `IntervalAction`; this only logs and carries them out.
class DeviceActivityMonitorExtension: DeviceActivityMonitor {
    override func intervalDidStart(for activity: DeviceActivityName) {
        super.intervalDidStart(for: activity)
        DebugLog.add("Interval started: \(activity.rawValue)")

        let settings = SettingsStore.load()
        perform(.whenStarted(activity, settings: settings), settings: settings)
    }

    override func intervalDidEnd(for activity: DeviceActivityName) {
        super.intervalDidEnd(for: activity)
        DebugLog.add("Interval ended: \(activity.rawValue)")

        let settings = SettingsStore.load()
        perform(.whenEnded(activity, settings: settings), settings: settings)
    }

    override func intervalWillEndWarning(for activity: DeviceActivityName) {
        super.intervalWillEndWarning(for: activity)
        DebugLog.add("Interval warning: \(activity.rawValue)")

        let settings = SettingsStore.load()
        perform(.whenWarned(activity, settings: settings), settings: settings)
    }

    private func perform(_ action: IntervalAction, settings: LockSettings) {
        switch action {
        case .none: break
        case .unshield: Blocker.unshield()
        case .shield: Blocker.shield(settings)
        case .endEmergency: Blocker.endEmergency(reason: "time limit")
        }
    }
}

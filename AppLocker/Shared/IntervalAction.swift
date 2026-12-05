import Foundation
import DeviceActivity

/// What the monitor extension does when a schedule starts or ends. Decided here so it can be tested.
enum IntervalAction: Equatable {
    case none
    case unshield
    case shield
    case endEmergency

    /// An allowed window started: unlock, unless blocking is off.
    static func whenStarted(_ activity: DeviceActivityName, settings: LockSettings) -> Self {
        activity.windowIndex != nil && settings.isEnabled ? .unshield : .none
    }

    /// A window or emergency ended: lock again, unless something else still allows the apps.
    static func whenEnded(_ activity: DeviceActivityName, settings: LockSettings, at date: Date = .now) -> Self {
        guard settings.isEnabled else { return .none }

        if activity == .emergency {
            return settings.emergencyStartedAt != nil ? .endEmergency : .none
        }
        if let index = activity.windowIndex {
            // Ignore the window that just ended: the callback can fire a few seconds early.
            return Blocker.isAllowed(settings, at: date, excluding: index) ? .none : .shield
        }
        return .none
    }

    /// Short emergencies end on the schedule's warning, which fires when their length is up.
    static func whenWarned(_ activity: DeviceActivityName, settings: LockSettings) -> Self {
        activity == .emergency && settings.emergencyStartedAt != nil ? .endEmergency : .none
    }
}

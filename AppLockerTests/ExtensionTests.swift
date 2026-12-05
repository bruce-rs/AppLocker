import Foundation
import Testing
import DeviceActivity
@testable import AppLocker

/// What the monitor extension does when schedules start and end.
struct IntervalActionTests {
    @Test func windowStartUnlocksOnlyWhileBlockingIsOn() {
        #expect(IntervalAction.whenStarted(.allowed(0), settings: .enabled()) == .unshield)
        #expect(IntervalAction.whenStarted(.allowed(0), settings: LockSettings()) == .none)
        #expect(IntervalAction.whenStarted(.emergency, settings: .enabled()) == .none)
    }

    @Test func windowEndLocksAgain() {
        // The callback can fire a few seconds before 13:30, while the ending window still "contains" now.
        let action = IntervalAction.whenEnded(.allowed(0), settings: .enabled(), at: today(13, 29))
        #expect(action == .shield)
    }

    @Test func windowEndKeepsAppsOpenWhenAnotherWindowOverlaps() {
        let settings = LockSettings.enabled(windows: [
            AllowedWindow(start: minutes(12), end: minutes(13)),
            AllowedWindow(start: minutes(12, 30), end: minutes(14)),
        ])
        #expect(IntervalAction.whenEnded(.allowed(0), settings: settings, at: today(13)) == .none)
    }

    @Test func emergencyEndsOnlyWhenOneIsRunning() {
        var settings = LockSettings.enabled()
        #expect(IntervalAction.whenEnded(.emergency, settings: settings) == .none)
        #expect(IntervalAction.whenWarned(.emergency, settings: settings) == .none)

        settings.emergencyStartedAt = today(15)
        #expect(IntervalAction.whenEnded(.emergency, settings: settings) == .endEmergency)
        #expect(IntervalAction.whenWarned(.emergency, settings: settings) == .endEmergency)
    }
}

/// The block screen's text.
struct ShieldContentTests {
    @Test func showsNextWindowAndEmergenciesLeft() {
        var settings = LockSettings.enabled()
        settings.emergenciesPerDay = 2

        let content = ShieldContent(appName: "Reddit", settings: settings, at: today(14))
        #expect(content.title == "Reddit is locked")
        #expect(content.subtitle == "Available again at 19:00.")
        #expect(content.emergencyButton == "Emergency: 15 min (2 left)")
    }

    @Test func hidesEmergencyButtonWhenNoneAreLeft() {
        var settings = LockSettings.enabled(windows: [])
        settings.emergenciesPerDay = 0

        let content = ShieldContent(appName: nil, settings: settings)
        #expect(content.title == "This app is locked")
        #expect(content.subtitle == "No allowed windows set.")
        #expect(content.emergencyButton == nil)
    }
}

import Foundation
import Testing
@testable import AppLocker

/// When apps are allowed: windows, midnight, the 15-minute minimum and emergencies.
struct ScheduleTests {
    @Test(arguments: [
        (minutes(11, 59), false),
        (minutes(12, 0), true),
        (minutes(13, 29), true),
        (minutes(13, 30), false),
    ])
    func windowIncludesStartButNotEnd(minute: Int, expected: Bool) {
        let window = AllowedWindow(start: minutes(12), end: minutes(13, 30))
        #expect(window.contains(minute) == expected)
    }

    @Test(arguments: [
        (minutes(23), true),
        (minutes(5, 59), true),
        (minutes(6), false),
        (minutes(21, 59), false),
    ])
    func overnightWindowWrapsPastMidnight(minute: Int, expected: Bool) {
        let window = AllowedWindow(start: minutes(22), end: minutes(6))
        #expect(window.contains(minute) == expected)
        #expect(window.durationMinutes == 8 * 60)
    }

    @Test func windowsShorterThan15MinutesNeverAllow() {
        let settings = LockSettings.enabled(windows: [AllowedWindow(start: minutes(12), end: minutes(12, 10))])
        #expect(!settings.windows[0].isValid)
        #expect(!Blocker.isAllowed(settings, at: today(12, 5)))
    }

    @Test func runningEmergencyAllowsOutsideWindows() {
        var settings = LockSettings.enabled()
        #expect(!Blocker.isAllowed(settings, at: today(15)))

        settings.emergencyUntil = today(15, 10)
        #expect(Blocker.isAllowed(settings, at: today(15)))
        #expect(!Blocker.isAllowed(settings, at: today(15, 10)))
    }

    @Test func nextWindowIsTheSoonestStartWrappingToTomorrow() throws {
        let settings = LockSettings.enabled()

        let afternoon = try #require(Blocker.nextWindow(settings, from: today(14)))
        #expect(afternoon.start == minutes(19))
        #expect(afternoon.minutesUntilStart(from: minutes(14)) == 5 * 60)

        let lateEvening = try #require(Blocker.nextWindow(settings, from: today(21)))
        #expect(lateEvening.start == minutes(12))
        #expect(lateEvening.minutesUntilStart(from: minutes(21)) == 15 * 60)
    }
}

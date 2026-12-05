import Foundation
import Testing
@testable import AppLocker

/// Saved settings and the daily emergency count.
struct SettingsTests {
    /// Settings saved by an early version: one `nfcKeyHash`, windows without names, no emergency keys.
    @Test func settingsFromOlderVersionsStillLoad() throws {
        let json = """
        {
            "isEnabled": true,
            "nfcKeyHash": "abc123",
            "windows": [{ "id": "6F9619FF-8B86-D011-B42D-00C04FC964FF", "start": 720, "end": 810 }]
        }
        """
        let settings = try JSONDecoder().decode(LockSettings.self, from: Data(json.utf8))

        #expect(settings.isEnabled)
        #expect(settings.nfcKeys.map(\.name) == ["Tag 1"])
        #expect(settings.nfcKeys.map(\.hash) == ["abc123"])
        #expect(settings.windows.map(\.name) == [""])
        #expect(settings.windows.first?.start == 720)
        #expect(settings.emergencyMinutes == 15)
        #expect(settings.emergenciesPerDay == 1)
    }

    @Test func settingsSurviveSavingAndLoading() throws {
        var settings = LockSettings.enabled()
        settings.nfcKeys = [NFCKey(name: "Kitchen", hash: "abc")]
        settings.emergencyUntil = today(15)

        let data = try JSONEncoder().encode(settings)
        #expect(try JSONDecoder().decode(LockSettings.self, from: data) == settings)
    }

    @Test func emergencyCountResetsOnANewDay() {
        var settings = LockSettings.enabled()
        settings.emergenciesPerDay = 3
        settings.emergenciesUsedOnLastDay = 2

        settings.lastEmergency = .now
        #expect(settings.emergenciesLeftToday == 1)

        settings.lastEmergency = Calendar.current.date(byAdding: .day, value: -1, to: .now)
        #expect(settings.emergenciesLeftToday == 3)
    }
}

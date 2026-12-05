import Foundation
import FamilyControls

/// A daily time range during which the locked apps are usable, in minutes since midnight.
struct AllowedWindow: Codable, Identifiable, Hashable {
    var id = UUID()
    /// Optional label, such as "Lunch".
    var name = ""
    var start: Int
    var end: Int

    /// DeviceActivity rejects schedules shorter than 15 minutes.
    static let minimumMinutes = 15
    static let minutesPerDay = 24 * 60

    var durationMinutes: Int { (end - start + Self.minutesPerDay) % Self.minutesPerDay }
    var isValid: Bool { durationMinutes >= Self.minimumMinutes }
    var label: String { "\(Self.format(start))–\(Self.format(end))" }

    func contains(_ minute: Int) -> Bool {
        start <= end ? (start..<end).contains(minute) : (minute >= start || minute < end)
    }

    /// Minutes from `minute` until this window next starts (0 if it starts this minute).
    func minutesUntilStart(from minute: Int) -> Int {
        (start - minute + Self.minutesPerDay) % Self.minutesPerDay
    }

    /// "09:05" for 545.
    static func format(_ minutes: Int) -> String {
        String(format: "%02d:%02d", minutes / 60, minutes % 60)
    }
}

extension AllowedWindow {
    // Custom decoding so windows saved before `name` existed still load.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        name = try container.decodeIfPresent(String.self, forKey: .name) ?? ""
        start = try container.decode(Int.self, forKey: .start)
        end = try container.decode(Int.self, forKey: .end)
    }
}

/// An NFC tag that unlocks blocking. Only a hash of the tag's hardware ID is stored.
struct NFCKey: Codable, Identifiable, Hashable {
    var id = UUID()
    var name: String
    /// SHA-256 of the tag's hardware ID.
    var hash: String

    var displayName: String { name.isEmpty ? "Unnamed tag" : name }
}

/// Everything the app and its extensions share. Saved as JSON in the App Group.
struct LockSettings: Codable, Equatable {
    var selection = FamilyActivitySelection()
    var windows: [AllowedWindow] = [
        AllowedWindow(name: "Lunch", start: 12 * 60, end: 13 * 60 + 30),
        AllowedWindow(name: "Evening", start: 19 * 60, end: 20 * 60 + 30),
    ]
    var isEnabled = false

    /// Registered NFC tags. While blocking is on, scanning any of them is required to turn it off
    /// or to change settings.
    var nfcKeys: [NFCKey] = []

    /// How long one emergency unlock keeps the locked apps unlocked.
    var emergencyMinutes = 15
    var emergenciesPerDay = 1

    /// Set while an emergency is running. `emergencyUntil` is when it ends.
    var emergencyStartedAt: Date?
    var emergencyUntil: Date?

    var lastEmergency: Date?
    var emergenciesUsedOnLastDay = 0

    static let maxWindows = 10
    static let maxNFCKeys = 10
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

    var validWindows: [AllowedWindow] { windows.filter(\.isValid) }
}

extension LockSettings {
    /// Tolerates settings saved by older versions that lack newer keys.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = LockSettings()
        selection = try container.decodeIfPresent(FamilyActivitySelection.self, forKey: .selection) ?? defaults.selection
        windows = try container.decodeIfPresent([AllowedWindow].self, forKey: .windows) ?? defaults.windows
        isEnabled = try container.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? defaults.isEnabled
        nfcKeys = try container.decodeIfPresent([NFCKey].self, forKey: .nfcKeys)
            ?? Self.legacyNFCKeys(from: decoder)
        emergencyMinutes = try container.decodeIfPresent(Int.self, forKey: .emergencyMinutes) ?? defaults.emergencyMinutes
        emergenciesPerDay = try container.decodeIfPresent(Int.self, forKey: .emergenciesPerDay) ?? defaults.emergenciesPerDay
        emergencyStartedAt = try container.decodeIfPresent(Date.self, forKey: .emergencyStartedAt)
        emergencyUntil = try container.decodeIfPresent(Date.self, forKey: .emergencyUntil)
        lastEmergency = try container.decodeIfPresent(Date.self, forKey: .lastEmergency)
        emergenciesUsedOnLastDay = try container.decodeIfPresent(Int.self, forKey: .emergenciesUsedOnLastDay)
            ?? (lastEmergency == nil ? 0 : 1)
    }

    /// Versions before multiple tags stored a single `nfcKeyHash`.
    private static func legacyNFCKeys(from decoder: Decoder) throws -> [NFCKey] {
        let legacy = try decoder.container(keyedBy: LegacyKeys.self)
        guard let hash = try legacy.decodeIfPresent(String.self, forKey: .nfcKeyHash) else { return [] }
        return [NFCKey(name: "Tag 1", hash: hash)]
    }

    private enum LegacyKeys: String, CodingKey {
        case nfcKeyHash
    }
}

import Foundation
import ManagedSettings
import DeviceActivity

// Files in Shared/ are compiled into the app and all three extensions. A new file here must be
// added to each extension's membership exceptions in the project (Target Membership in Xcode).

/// Must match the App Group added to every target in Signing & Capabilities.
let appGroupID = "group.pub.brs.applocker"

extension UserDefaults {
    /// Storage shared by the app and its extensions.
    static let appGroup = UserDefaults(suiteName: appGroupID)!
}

extension ManagedSettingsStore.Name {
    static let appLocker = Self("appLocker")
}

extension DeviceActivityName {
    static let emergency = Self("emergency")

    static func allowed(_ index: Int) -> Self { Self("allowed-\(index)") }

    /// The index of the allowed window this activity belongs to, if it is one.
    var windowIndex: Int? {
        rawValue.hasPrefix("allowed-") ? Int(rawValue.dropFirst("allowed-".count)) : nil
    }
}

import Foundation
import OSLog

/// Small log shared through the App Group so extension activity is visible in the app.
enum DebugLog {
    private static let key = "debugLog"
    private static let maxEntries = 100
    private static var defaults: UserDefaults { .appGroup }
    private static let logger = Logger(subsystem: "pub.brs.applocker", category: "AppLocker")

    static func add(_ message: String) {
        logger.log("\(message, privacy: .public)")
        let line = "\(Date.now.formatted(date: .omitted, time: .standard))  \(message)"
        // Must be an Array: an ArraySlice isn't a property-list type and crashes UserDefaults.
        defaults.set(Array((entries() + [line]).suffix(maxEntries)), forKey: key)
    }

    static func entries() -> [String] {
        defaults.stringArray(forKey: key) ?? []
    }

    static func clear() {
        defaults.removeObject(forKey: key)
    }
}

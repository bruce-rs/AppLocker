import SwiftUI
import FamilyControls

/// The app's state and actions, shared by all screens through the environment.
@Observable
final class AppModel {
    /// The user's settings as edited in the app. Changes are saved by `settingsDidChange()`.
    var settings = SettingsStore.load()

    /// Set after scanning a registered tag; cleared when the app goes to the background.
    var isSettingsUnlocked = false

    /// The last scheduling problem, shown on the home screen.
    var scheduleError: String?

    /// The last NFC problem, such as scanning an unregistered tag.
    var nfcError: String?

    /// The tag found by "Identify a tag", highlighted for a few seconds.
    var identifiedKeyID: UUID?

    private let scanner = NFCKeyScanner()

    // MARK: Derived state

    /// While blocking is on, changing settings requires scanning a registered tag first.
    var isLocked: Bool {
        settings.isEnabled && !settings.nfcKeys.isEmpty && !isSettingsUnlocked
    }

    var canTurnOn: Bool { settings.hasSelection && !settings.nfcKeys.isEmpty }
    var canAddWindow: Bool { settings.windows.count < LockSettings.maxWindows }
    var canAddKey: Bool { settings.nfcKeys.count < LockSettings.maxNFCKeys }
    var isNFCAvailable: Bool { NFCKeyScanner.isAvailable }

    private var registeredHashes: Set<String> { Set(settings.nfcKeys.map(\.hash)) }

    // MARK: Lifecycle

    /// Saves edits and updates the schedules and shield to match.
    func settingsDidChange() {
        let saved = SettingsStore.saveUserSettings(from: settings)
        guard saved == settings else {
            // Pick up emergency state written by the extensions; this calls us again once.
            settings = saved
            return
        }
        scheduleAndReconcile()
    }

    /// Called when the app comes to the foreground.
    func didBecomeActive() {
        // The extensions may have changed settings (e.g. an emergency unlock).
        settings = SettingsStore.load()
        // Re-register the schedules in case iOS dropped them, then fix the shield.
        scheduleAndReconcile()
    }

    func didEnterBackground() {
        isSettingsUnlocked = false
    }

    private func scheduleAndReconcile() {
        do {
            try Blocker.startMonitoring(settings)
            scheduleError = nil
        } catch {
            scheduleError = "Couldn't schedule: \(error.localizedDescription)"
        }
        Blocker.reconcile(settings)
    }

    // MARK: Blocking

    func turnOn() {
        settings.isEnabled = true
    }

    /// Turning blocking off requires a registered tag, unless settings were already unlocked with one.
    func turnOff() async {
        if isLocked {
            guard await scan(
                prompt: "Scan one of your tags to turn blocking off.",
                success: "Blocking turned off.",
                accepted: registeredHashes
            ) != nil else { return }
        }
        settings.isEnabled = false
    }

    func unlockSettings() async {
        if await scan(prompt: "Scan one of your tags to change settings.", success: "Settings unlocked.", accepted: registeredHashes) != nil {
            isSettingsUnlocked = true
        }
    }

    func lockSettings() {
        isSettingsUnlocked = false
    }

    func resetEmergencies() {
        Blocker.resetEmergencies()
        settings = SettingsStore.load()
    }

    // MARK: Windows

    func addWindow() {
        guard canAddWindow else { return }
        settings.windows.append(AllowedWindow(start: 9 * 60, end: 9 * 60 + 30))
    }

    // MARK: NFC tags

    /// Scans and registers a new tag. Returns it so the caller can offer to name it.
    func registerKey() async -> NFCKey? {
        guard canAddKey,
              let hash = await scan(
                  prompt: "Hold the new NFC tag near the top of the iPhone.",
                  success: "Tag registered.",
                  rejected: registeredHashes
              )
        else { return nil }

        let key = NFCKey(name: "Tag \(settings.nfcKeys.count + 1)", hash: hash)
        settings.nfcKeys.append(key)
        return key
    }

    func rename(_ key: NFCKey, to name: String) {
        guard let index = settings.nfcKeys.firstIndex(where: { $0.id == key.id }) else { return }
        settings.nfcKeys[index].name = name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Scans a tag and highlights it in the list, so you can tell which physical tag is which.
    func identifyKey() async {
        let keys = settings.nfcKeys
        guard let hash = await scan(
            prompt: "Hold a tag near the top of the iPhone to see which one it is.",
            success: "Tag found.",
            accepted: registeredHashes,
            describe: { hash in keys.first { $0.hash == hash }.map { "This is “\($0.displayName)”." } ?? "Tag found." }
        ), let key = keys.first(where: { $0.hash == hash }) else { return }

        withAnimation { identifiedKeyID = key.id }
        try? await Task.sleep(for: .seconds(5))
        if identifiedKeyID == key.id {
            withAnimation { identifiedKeyID = nil }
        }
    }

    /// Returns the scanned tag's hash, or nil if cancelled or failed (the error goes to `nfcError`).
    private func scan(
        prompt: String,
        success: String,
        accepted: Set<String>? = nil,
        rejected: Set<String> = [],
        describe: ((String) -> String)? = nil
    ) async -> String? {
        nfcError = nil
        do {
            return try await scanner.scan(
                prompt: prompt,
                successMessage: success,
                accepted: accepted,
                rejected: rejected,
                describe: describe
            )
        } catch {
            if !NFCKeyScanner.isCancellation(error) && !(error is CancellationError) {
                nfcError = error.localizedDescription
            }
            return nil
        }
    }
}

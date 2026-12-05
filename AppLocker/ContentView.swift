import SwiftUI
import FamilyControls

struct ContentView: View {
    @ObservedObject private var auth = AuthorizationCenter.shared
    @State private var settings = SettingsStore.load()
    @State private var showPicker = false
    @State private var showResetConfirmation = false
    @State private var logEntries: [String] = []
    @State private var errorMessage: String?
    @State private var nfcMessage: String?
    @State private var scanner = NFCKeyScanner()
    @State private var renamingKey: NFCKey?
    @State private var renameText = ""
    @State private var showRename = false
    /// The tag found by "Identify a tag", highlighted for a few seconds.
    @State private var identifiedKeyID: UUID?

    /// Set after scanning a registered tag; cleared when the app goes to the background.
    @State private var settingsUnlocked = false
    @Environment(\.scenePhase) private var scenePhase

    /// While blocking is on, changing settings requires scanning a registered tag first.
    private var isLocked: Bool {
        settings.isEnabled && !settings.nfcKeys.isEmpty && !settingsUnlocked
    }

    var body: some View {
        NavigationStack {
            Form {
                if auth.authorizationStatus != .approved {
                    permissionSection
                } else {
                    statusSection
                    nfcSection
                    appsSection
                    windowsSection
                    emergencySection
                    #if DEBUG
                    debugSection
                    #endif
                }
            }
            .navigationTitle("AppLocker")
            .familyActivityPicker(isPresented: $showPicker, selection: $settings.selection)
            .onChange(of: settings) { apply() }
            .onChange(of: scenePhase, initial: true) {
                // Not on .inactive: the NFC scan sheet makes the app inactive.
                if scenePhase == .background { settingsUnlocked = false }
                guard scenePhase == .active else { return }
                // The extensions may have changed settings (e.g. emergency unlock).
                settings = SettingsStore.load()
                // Re-register the schedules in case iOS dropped them, then fix the shield.
                scheduleAndReconcile()
                #if DEBUG
                logEntries = DebugLog.entries()
                #endif
            }
        }
    }

    // MARK: Sections

    private var permissionSection: some View {
        Section {
            Text("AppLocker needs Screen Time access to block apps.")
            Button("Grant Screen Time access") {
                Task {
                    do {
                        try await AuthorizationCenter.shared.requestAuthorization(for: .individual)
                    } catch {
                        errorMessage = error.localizedDescription
                    }
                }
            }
            if let errorMessage {
                Text(errorMessage).foregroundStyle(.red)
            }
        }
    }

    private var statusSection: some View {
        Section {
            Toggle("Blocking enabled", isOn: blockingBinding)
                .disabled(!settings.hasSelection || (!settings.isEnabled && settings.nfcKeys.isEmpty))
            TimelineView(.periodic(from: .now, by: 30)) { context in
                Label(statusText(at: context.date), systemImage: statusIcon(at: context.date))
                    .foregroundStyle(.secondary)
            }
            if settings.isEnabled && !settings.nfcKeys.isEmpty {
                if settingsUnlocked {
                    Button("Lock settings", systemImage: "lock") { settingsUnlocked = false }
                } else {
                    Button("Scan a tag to change settings", systemImage: "wave.3.right") {
                        Task { await unlockSettings() }
                    }
                }
            }
            if let errorMessage {
                Text(errorMessage).foregroundStyle(.red)
            }
        }
    }

    private var nfcSection: some View {
        Section {
            ForEach(settings.nfcKeys) { key in
                let isIdentified = identifiedKeyID == key.id
                Button {
                    startRenaming(key)
                } label: {
                    Label {
                        HStack {
                            Text(key.displayName)
                                .foregroundStyle(key.name.isEmpty ? .secondary : .primary)
                            Spacer()
                            if isIdentified {
                                Text("Scanned").font(.caption.bold()).foregroundStyle(.tint)
                            }
                        }
                    } icon: {
                        Image(systemName: "wave.3.right.circle.fill")
                    }
                }
                .disabled(isLocked)
                .listRowBackground(isIdentified ? Color.accentColor.opacity(0.2) : nil)
                .deleteDisabled(isLocked)
                .moveDisabled(isLocked)
            }
            .onDelete { settings.nfcKeys.remove(atOffsets: $0) }
            // Touch and hold a row, then drag it.
            .onMove { settings.nfcKeys.move(fromOffsets: $0, toOffset: $1) }

            if settings.nfcKeys.count < LockSettings.maxNFCKeys {
                Button(settings.nfcKeys.isEmpty ? "Register NFC tag" : "Add another tag") {
                    Task { await registerKey() }
                }
                .disabled(isLocked || !NFCKeyScanner.isAvailable)
            }
            if !settings.nfcKeys.isEmpty {
                // Allowed while locked: it only shows which tag is which and changes nothing.
                Button("Identify a tag") {
                    Task { await identifyKey() }
                }
                .disabled(!NFCKeyScanner.isAvailable)
            }
            if let nfcMessage {
                Text(nfcMessage).foregroundStyle(.red)
            }
        } header: {
            Text("NFC tags (\(settings.nfcKeys.count) of \(LockSettings.maxNFCKeys))")
        } footer: {
            if settings.nfcKeys.isEmpty {
                Text("Register an NFC tag (sticker, card or key fob) to turn blocking on. Turning it off will require scanning a registered tag.")
            } else {
                Text("Scan any of these tags to turn blocking off or change settings. Place them where you want to be allowed in, like the kitchen or the car. Tap a tag to rename it, or touch and hold to drag it to a new place.")
            }
        }
        .alert("Rename tag", isPresented: $showRename, presenting: renamingKey) { key in
            TextField("Name", text: $renameText)
            Button("Save") {
                if let index = settings.nfcKeys.firstIndex(where: { $0.id == key.id }) {
                    settings.nfcKeys[index].name = renameText.trimmingCharacters(in: .whitespacesAndNewlines)
                }
            }
            Button("Cancel", role: .cancel) {}
        }
    }

    private var appsSection: some View {
        Section("Locked apps") {
            ForEach(Array(settings.selection.applicationTokens), id: \.self) { token in
                Label(token)
            }
            ForEach(Array(settings.selection.categoryTokens), id: \.self) { token in
                Label(token)
            }
            ForEach(Array(settings.selection.webDomainTokens), id: \.self) { token in
                Label(token)
            }
            Button(settings.hasSelection ? "Change apps" : "Choose apps") { showPicker = true }
                .disabled(isLocked)
        }
    }

    private var windowsSection: some View {
        Section {
            ForEach($settings.windows) { $window in
                HStack {
                    DatePicker("From", selection: timeBinding($window.start), displayedComponents: .hourAndMinute)
                        .labelsHidden()
                    Text("–")
                    DatePicker("To", selection: timeBinding($window.end), displayedComponents: .hourAndMinute)
                        .labelsHidden()
                    if !window.isValid {
                        Spacer()
                        Image(systemName: "exclamationmark.triangle").foregroundStyle(.orange)
                    }
                }
                // Separators align to the first Text by default, which here is the "–".
                .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
                .disabled(isLocked)
                .deleteDisabled(isLocked)
            }
            .onDelete { settings.windows.remove(atOffsets: $0) }

            if settings.windows.count < 10 {
                Button("Add window") {
                    settings.windows.append(AllowedWindow(start: 9 * 60, end: 9 * 60 + 30))
                }
                .disabled(isLocked)
            }
        } header: {
            Text("Allowed windows")
        } footer: {
            Text("Apps are blocked outside these times, every day. Windows must be at least \(AllowedWindow.minimumMinutes) minutes.")
        }
    }

    private var emergencySection: some View {
        Section {
            Group {
                Stepper(value: $settings.emergencyMinutes, in: LockSettings.emergencyMinutesRange) {
                    LabeledContent("Length", value: "\(settings.emergencyMinutes) min")
                }
                Stepper(value: $settings.emergenciesPerDay, in: LockSettings.emergenciesPerDayRange) {
                    LabeledContent("Per day", value: "\(settings.emergenciesPerDay)")
                }
            }
            .disabled(isLocked)
            Label(
                "\(settings.emergenciesLeftToday) of \(settings.emergenciesPerDay) left today",
                systemImage: "exclamationmark.shield"
            )
            #if DEBUG
            Button("Reset emergency unlocks", role: .destructive) {
                showResetConfirmation = true
            }
            .disabled(isLocked)
            .confirmationDialog(
                "Reset emergency unlocks?",
                isPresented: $showResetConfirmation,
                titleVisibility: .visible
            ) {
                Button("Reset", role: .destructive) {
                    Blocker.resetEmergencies()
                    settings = SettingsStore.load()
                }
            } message: {
                Text("Ends any running emergency and restores today's unlocks. Length and per-day settings are kept.")
            }
            #endif
        } header: {
            Text("Emergency unlocks")
        } footer: {
            Text("Unlock from the block screen in an emergency. All locked apps stay unlocked until the time is up, even if you leave them.")
        }
    }

    #if DEBUG
    private var debugSection: some View {
        Section("Debug log") {
            DisclosureGroup("Show log (\(logEntries.count))") {
                // Identified by position: the same line can appear twice in one second.
                ForEach(Array(logEntries.enumerated().reversed()), id: \.offset) { _, entry in
                    Text(entry).font(.caption.monospaced())
                }
            }
            Button("Refresh") { logEntries = DebugLog.entries() }
            Button("Clear log", role: .destructive) {
                DebugLog.clear()
                logEntries = []
            }
        }
        .onAppear { logEntries = DebugLog.entries() }
    }
    #endif

    // MARK: NFC key

    private var registeredHashes: Set<String> { Set(settings.nfcKeys.map(\.hash)) }

    /// Turning blocking on is free; turning it off requires scanning a registered tag
    /// unless settings were already unlocked with one.
    private var blockingBinding: Binding<Bool> {
        Binding(
            get: { settings.isEnabled },
            set: { isOn in
                guard !isOn, isLocked else {
                    settings.isEnabled = isOn
                    return
                }
                Task {
                    if await scanKey(prompt: "Scan one of your tags to turn blocking off.", success: "Blocking turned off.", accepted: registeredHashes) != nil {
                        settings.isEnabled = false
                    }
                }
            }
        )
    }

    private func unlockSettings() async {
        if await scanKey(prompt: "Scan one of your tags to change settings.", success: "Settings unlocked.", accepted: registeredHashes) != nil {
            settingsUnlocked = true
        }
    }

    private func registerKey() async {
        guard settings.nfcKeys.count < LockSettings.maxNFCKeys else { return }
        if let hash = await scanKey(prompt: "Hold the new NFC tag near the top of the iPhone.", success: "Tag registered.", rejected: registeredHashes) {
            let key = NFCKey(name: "Tag \(settings.nfcKeys.count + 1)", hash: hash)
            settings.nfcKeys.append(key)
            startRenaming(key)
        }
    }

    private func startRenaming(_ key: NFCKey) {
        renameText = key.name
        renamingKey = key
        showRename = true
    }

    /// Scans a tag and highlights it in the list, so you can tell which physical tag is which.
    private func identifyKey() async {
        let keys = settings.nfcKeys
        guard let hash = await scanKey(
            prompt: "Hold a tag near the top of the iPhone to see which one it is.",
            success: "Tag found.",
            accepted: registeredHashes,
            describe: { hash in keys.first { $0.hash == hash }.map { "This is “\($0.displayName)”." } ?? "Tag found." }
        ), let key = settings.nfcKeys.first(where: { $0.hash == hash }) else { return }

        withAnimation { identifiedKeyID = key.id }
        try? await Task.sleep(for: .seconds(5))
        if identifiedKeyID == key.id {
            withAnimation { identifiedKeyID = nil }
        }
    }

    /// Returns the scanned tag's hash, or nil if cancelled or failed (the error is shown in the NFC section).
    private func scanKey(
        prompt: String,
        success: String,
        accepted: Set<String>? = nil,
        rejected: Set<String> = [],
        describe: ((String) -> String)? = nil
    ) async -> String? {
        nfcMessage = nil
        do {
            return try await scanner.scan(prompt: prompt, successMessage: success, accepted: accepted, rejected: rejected, describe: describe)
        } catch {
            if !NFCKeyScanner.isCancellation(error) && !(error is CancellationError) {
                nfcMessage = error.localizedDescription
            }
            return nil
        }
    }

    // MARK: Helpers

    private func apply() {
        let saved = SettingsStore.saveUserSettings(from: settings)
        if saved != settings {
            // Pick up emergency state written by the extensions; this re-runs apply() once.
            settings = saved
            return
        }
        scheduleAndReconcile()
    }

    private func scheduleAndReconcile() {
        do {
            try Blocker.startMonitoring(settings)
            errorMessage = nil
        } catch {
            errorMessage = "Couldn't schedule: \(error.localizedDescription)"
        }
        Blocker.reconcile(settings)
    }

    private func statusText(at date: Date) -> String {
        guard settings.isEnabled else {
            return settings.hasSelection ? "Not blocking" : "Choose apps to lock first"
        }
        if let until = settings.emergencyUntil, until > date {
            return "Emergency unlock until \(until.formatted(date: .omitted, time: .shortened))"
        }
        if let window = Blocker.currentWindow(settings, at: date) {
            return "Allowed until \(AllowedWindow.format(window.end))"
        }
        return Blocker.nextUnlock(settings, from: date).map { "Blocked · opens at \($0)" } ?? "Blocked"
    }

    private func statusIcon(at date: Date) -> String {
        settings.isEnabled && !Blocker.isAllowed(settings, at: date) ? "lock.fill" : "lock.open"
    }

    private func timeBinding(_ minutes: Binding<Int>) -> Binding<Date> {
        Binding(
            get: {
                Calendar.current.date(
                    bySettingHour: minutes.wrappedValue / 60, minute: minutes.wrappedValue % 60, second: 0, of: .now
                ) ?? .now
            },
            set: { minutes.wrappedValue = Blocker.minuteOfDay($0) }
        )
    }
}

#Preview {
    ContentView()
}

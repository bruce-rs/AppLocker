import SwiftUI
import FamilyControls

struct ContentView: View {
    @ObservedObject private var auth = AuthorizationCenter.shared
    @State private var settings = SettingsStore.load()
    @State private var showPicker = false
    @State private var errorMessage: String?
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        NavigationStack {
            Form {
                if auth.authorizationStatus != .approved {
                    permissionSection
                } else {
                    statusSection
                    appsSection
                    windowsSection
                    emergencySection
                }
            }
            .navigationTitle("AppLocker")
            .familyActivityPicker(isPresented: $showPicker, selection: $settings.selection)
            .onChange(of: settings) { apply() }
            .onChange(of: scenePhase) {
                guard scenePhase == .active else { return }
                // The extensions may have changed settings (e.g. emergency unlock).
                settings = SettingsStore.load()
                Blocker.reconcile(settings)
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
            Toggle("Blocking enabled", isOn: $settings.isEnabled)
                .disabled(!settings.hasSelection)
            TimelineView(.periodic(from: .now, by: 30)) { context in
                Label(statusText(at: context.date), systemImage: statusIcon(at: context.date))
                    .foregroundStyle(.secondary)
            }
            if let errorMessage {
                Text(errorMessage).foregroundStyle(.red)
            }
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
            }
            .onDelete { settings.windows.remove(atOffsets: $0) }

            if settings.windows.count < 10 {
                Button("Add window") {
                    settings.windows.append(AllowedWindow(start: 9 * 60, end: 9 * 60 + 30))
                }
            }
        } header: {
            Text("Allowed windows")
        } footer: {
            Text("Apps are blocked outside these times, every day. Windows must be at least \(AllowedWindow.minimumMinutes) minutes.")
        }
    }

    private var emergencySection: some View {
        Section {
            Label(
                settings.emergencyAvailable ? "Emergency unlock available today" : "Emergency unlock used today",
                systemImage: "exclamationmark.shield"
            )
        } footer: {
            Text("Once a day you can unlock for \(LockSettings.emergencyMinutes) minutes from the block screen.")
        }
    }

    // MARK: Helpers

    private func apply() {
        SettingsStore.save(settings)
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

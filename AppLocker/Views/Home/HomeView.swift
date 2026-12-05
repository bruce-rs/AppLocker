import SwiftUI
import FamilyControls

/// What's happening right now, with each group of settings one tap away.
struct HomeView: View {
    @Environment(AppModel.self) private var model
    @State private var isPickerPresented = false
    @State private var isDebugLogPresented = false
    @AppStorage(Appearance.storageKey) private var appearance = Appearance.system

    var body: some View {
        @Bindable var model = model
        let settings = model.settings

        List {
            Section {
                StatusCard()
            }

            if settings.isEnabled && !settings.nfcKeys.isEmpty {
                Section {
                    SettingsLockRow()
                }
            }

            if let error = model.scheduleError ?? model.nfcError {
                Section {
                    Text(error).foregroundStyle(.red)
                }
            }

            Section("Setup") {
                Button {
                    isPickerPresented = true
                } label: {
                    SetupRow(title: "Locked apps", summary: selectionSummary, systemImage: "square.grid.2x2.fill", color: .indigo)
                }
                .disabled(model.isLocked)

                NavigationLink {
                    WindowsView()
                } label: {
                    SetupRow(title: "Allowed windows", summary: windowsSummary, systemImage: "clock.fill", color: .blue)
                }

                NavigationLink {
                    EmergencyView()
                } label: {
                    SetupRow(title: "Emergency unlocks", summary: emergencySummary, systemImage: "exclamationmark.shield.fill", color: .red)
                }

                NavigationLink {
                    TagsView()
                } label: {
                    SetupRow(title: "NFC tags", summary: tagsSummary, systemImage: "wave.3.right", color: .green)
                }
            }

            // Only changes how the app looks, so it stays available while settings are locked.
            Section {
                Picker(selection: $appearance) {
                    ForEach(Appearance.allCases) { appearance in
                        Text(appearance.title).tag(appearance)
                    }
                } label: {
                    SetupRow(title: "Appearance", systemImage: "circle.lefthalf.filled", color: .gray)
                }
            }
        }
        .navigationTitle("App Locker")
        .familyActivityPicker(isPresented: $isPickerPresented, selection: $model.settings.selection)
        #if DEBUG
        .toolbar {
            Button("Debug log", systemImage: "ladybug") { isDebugLogPresented = true }
        }
        .sheet(isPresented: $isDebugLogPresented) {
            NavigationStack { DebugLogView() }
        }
        #endif
    }

    // MARK: Summaries

    private var selectionSummary: String {
        let selection = model.settings.selection
        let parts = [
            Self.count(selection.applicationTokens.count, "app", "apps"),
            Self.count(selection.categoryTokens.count, "category", "categories"),
            Self.count(selection.webDomainTokens.count, "website", "websites"),
        ].compactMap(\.self)
        return parts.isEmpty ? "None chosen" : parts.joined(separator: ", ")
    }

    private var windowsSummary: String {
        let windows = model.settings.validWindows
        return windows.isEmpty ? "None" : windows.map(\.label).joined(separator: " · ")
    }

    private var emergencySummary: String {
        let settings = model.settings
        guard settings.emergenciesPerDay > 0 else { return "Off" }
        return "\(settings.emergenciesLeftToday) of \(settings.emergenciesPerDay) left today · \(settings.emergencyMinutes) min each"
    }

    private var tagsSummary: String {
        let keys = model.settings.nfcKeys
        return keys.isEmpty ? "None registered" : keys.map(\.displayName).joined(separator: ", ")
    }

    /// "1 app", "3 apps", or nil for zero.
    private static func count(_ count: Int, _ singular: String, _ plural: String) -> String? {
        count == 0 ? nil : "\(count) \(count == 1 ? singular : plural)"
    }
}

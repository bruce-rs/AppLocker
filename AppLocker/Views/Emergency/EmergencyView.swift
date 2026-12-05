import SwiftUI

/// How long emergency unlocks last and how many you get per day.
struct EmergencyView: View {
    @Environment(AppModel.self) private var model
    #if DEBUG
    @State private var isResetConfirmationPresented = false
    #endif

    var body: some View {
        @Bindable var model = model
        let settings = model.settings

        List {
            Section {
                VStack(spacing: 12) {
                    UnlockPills(left: settings.emergenciesLeftToday, total: settings.emergenciesPerDay)
                    Text(settings.emergenciesPerDay == 0
                        ? "Emergency unlocks are off"
                        : "\(settings.emergenciesLeftToday) of \(settings.emergenciesPerDay) left today")
                        .font(.title2.bold())
                    Text(statusLine)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
            }

            Section {
                Stepper(value: $model.settings.emergencyMinutes, in: LockSettings.emergencyMinutesRange) {
                    LabeledContent("Length", value: "\(settings.emergencyMinutes) min")
                }
                Stepper(value: $model.settings.emergenciesPerDay, in: LockSettings.emergenciesPerDayRange) {
                    LabeledContent("Per day", value: "\(settings.emergenciesPerDay)")
                }
            } footer: {
                Text("Unlock from the block screen in an emergency. All locked apps stay unlocked until the time is up, even if you leave them.")
            }
            .disabled(model.isLocked)

            #if DEBUG
            Section("Debug builds only") {
                Button("Reset emergency unlocks", role: .destructive) {
                    isResetConfirmationPresented = true
                }
                .disabled(model.isLocked)
                .confirmationDialog(
                    "Reset emergency unlocks?",
                    isPresented: $isResetConfirmationPresented,
                    titleVisibility: .visible
                ) {
                    Button("Reset", role: .destructive) { model.resetEmergencies() }
                } message: {
                    Text("Ends any running emergency and restores today's unlocks. Length and per-day settings are kept.")
                }
            }
            #endif
        }
        .navigationTitle("Emergency unlocks")
    }

    private var statusLine: String {
        if let until = model.settings.emergencyUntil, until > .now {
            "Running until \(until.formatted(date: .omitted, time: .shortened))"
        } else {
            "Resets at midnight"
        }
    }
}

/// One pill per daily unlock; the ones still available are filled.
private struct UnlockPills: View {
    let left: Int
    let total: Int

    var body: some View {
        HStack(spacing: 8) {
            ForEach(0..<total, id: \.self) { index in
                Capsule()
                    .fill(index < left ? Color.red : Color(.systemGray4))
                    .frame(maxWidth: 40)
                    .frame(height: 12)
            }
        }
        .accessibilityHidden(true)
    }
}

import SwiftUI

/// Shows whether settings are locked while blocking is on, with the action to change that.
struct SettingsLockRow: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let isUnlocked = model.isSettingsUnlocked
        HStack(spacing: 12) {
            Image(systemName: isUnlocked ? "lock.open" : "lock")
                .foregroundStyle(.secondary)
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 1) {
                Text(isUnlocked ? "Settings are unlocked" : "Settings are locked")
                    .font(.subheadline.weight(.semibold))
                Text(isUnlocked ? "They lock again when you leave the app" : "Scan a tag to make changes")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            if isUnlocked {
                Button("Lock") { model.lockSettings() }
                    .buttonStyle(.bordered)
            } else {
                Button("Scan") {
                    Task { await model.unlockSettings() }
                }
                .buttonStyle(.borderedProminent)
                .disabled(!model.isNFCAvailable)
            }
        }
        .buttonBorderShape(.capsule)
    }
}

import SwiftUI
import FamilyControls

/// Asks for Screen Time access, which App Locker needs before it can block anything.
struct PermissionView: View {
    @State private var errorMessage: String?

    var body: some View {
        ContentUnavailableView {
            Label("Screen Time access needed", systemImage: "hourglass")
        } description: {
            Text("App Locker uses Screen Time to block the apps you choose.")
            if let errorMessage {
                Text(errorMessage).foregroundStyle(.red)
            }
        } actions: {
            Button("Grant access") {
                Task { await requestAuthorization() }
            }
            .buttonStyle(.borderedProminent)
        }
        .navigationTitle("App Locker")
    }

    private func requestAuthorization() async {
        do {
            try await AuthorizationCenter.shared.requestAuthorization(for: .individual)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

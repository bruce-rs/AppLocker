import SwiftUI
import FamilyControls

/// Shows the home screen once Screen Time access is granted, and keeps settings in sync.
struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    @ObservedObject private var authorization = AuthorizationCenter.shared

    var body: some View {
        NavigationStack {
            if authorization.authorizationStatus == .approved {
                HomeView()
            } else {
                PermissionView()
            }
        }
        .onChange(of: model.settings) { model.settingsDidChange() }
        .onChange(of: scenePhase, initial: true) {
            switch scenePhase {
            case .active: model.didBecomeActive()
            // Not on .inactive: the NFC scan sheet makes the app inactive.
            case .background: model.didEnterBackground()
            default: break
            }
        }
    }
}

#Preview {
    RootView()
        .environment(AppModel())
}

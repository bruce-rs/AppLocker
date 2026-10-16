import ManagedSettings
import ManagedSettingsUI
import UIKit

/// Customises the block screen shown when opening a locked app.
class ShieldConfigurationExtension: ShieldConfigurationDataSource {
    override func configuration(shielding application: Application) -> ShieldConfiguration {
        makeConfiguration(name: application.localizedDisplayName)
    }

    override func configuration(shielding application: Application, in category: ActivityCategory) -> ShieldConfiguration {
        makeConfiguration(name: application.localizedDisplayName)
    }

    override func configuration(shielding webDomain: WebDomain) -> ShieldConfiguration {
        makeConfiguration(name: webDomain.domain)
    }

    override func configuration(shielding webDomain: WebDomain, in category: ActivityCategory) -> ShieldConfiguration {
        makeConfiguration(name: webDomain.domain)
    }

    private func makeConfiguration(name: String?) -> ShieldConfiguration {
        let settings = SettingsStore.load()
        let subtitle = Blocker.nextUnlock(settings).map { "Available again at \($0)." } ?? "No allowed windows set."

        return ShieldConfiguration(
            backgroundBlurStyle: .systemUltraThinMaterialDark,
            backgroundColor: UIColor.black.withAlphaComponent(0.6),
            icon: UIImage(systemName: "lock.fill"),
            title: .init(text: "\(name ?? "This app") is locked", color: .white),
            subtitle: .init(text: subtitle, color: .lightGray),
            primaryButtonLabel: .init(text: "Close", color: .black),
            primaryButtonBackgroundColor: .white,
            secondaryButtonLabel: settings.emergencyAvailable
                ? .init(
                    text: "Emergency: \(settings.emergencyMinutes) min (\(settings.emergenciesLeftToday) left)",
                    color: .white
                )
                : nil
        )
    }
}

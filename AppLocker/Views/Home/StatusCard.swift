import SwiftUI

/// The home screen's top card: whether apps are blocked right now, today's windows, and the main action.
struct StatusCard: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            let status = BlockingStatus(settings: model.settings, date: context.date)
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 14) {
                    Image(systemName: status.symbol)
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(status.tint)
                        .frame(width: 52, height: 52)
                        .background(status.tint.opacity(0.18), in: .circle)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(status.title)
                            .font(.title.bold())
                        Text(status.detail)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                .accessibilityElement(children: .combine)

                DayTimeline(windows: model.settings.validWindows, now: context.date)

                actionButton
            }
            .padding(.vertical, 8)
        }
    }

    @ViewBuilder
    private var actionButton: some View {
        if model.settings.isEnabled {
            Button {
                Task { await model.turnOff() }
            } label: {
                Label(
                    model.isLocked ? "Scan a tag to turn off" : "Turn off",
                    systemImage: model.isLocked ? "wave.3.right" : "lock.open"
                )
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .tint(.primary)
            .disabled(model.isLocked && !model.isNFCAvailable)
        } else {
            Button {
                model.turnOn()
            } label: {
                Label("Turn on blocking", systemImage: "lock")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .disabled(!model.canTurnOn)
        }
    }
}

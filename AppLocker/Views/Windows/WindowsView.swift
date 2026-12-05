import SwiftUI

/// The daily windows when locked apps can be used.
struct WindowsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model

        List {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Today")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    TimelineView(.periodic(from: .now, by: 60)) { context in
                        DayTimeline(windows: model.settings.validWindows, now: context.date, barHeight: 28)
                    }
                    Text(allowedSummary)
                }
                .padding(.vertical, 4)
            }

            Section {
                ForEach($model.settings.windows) { $window in
                    WindowRow(window: $window)
                        .disabled(model.isLocked)
                        .deleteDisabled(model.isLocked)
                }
                .onDelete { model.settings.windows.remove(atOffsets: $0) }

                if model.canAddWindow {
                    Button("Add window", systemImage: "plus.circle.fill") { model.addWindow() }
                        .disabled(model.isLocked)
                }
            } footer: {
                Text("Apps are blocked outside these times, every day. Windows must be at least \(AllowedWindow.minimumMinutes) minutes. Swipe left to delete.")
            }
        }
        .navigationTitle("Allowed windows")
    }

    /// "3 h allowed · 21 h blocked". Overlapping windows are counted once.
    private var allowedSummary: String {
        var isAllowed = [Bool](repeating: false, count: AllowedWindow.minutesPerDay)
        for window in model.settings.validWindows {
            for offset in 0..<window.durationMinutes {
                isAllowed[(window.start + offset) % AllowedWindow.minutesPerDay] = true
            }
        }
        let allowed = isAllowed.count(where: \.self)
        let blocked = AllowedWindow.minutesPerDay - allowed
        return "\(DurationText.minutes(allowed)) allowed · \(DurationText.minutes(blocked)) blocked"
    }
}

private struct WindowRow: View {
    @Binding var window: AllowedWindow

    var body: some View {
        HStack(spacing: 8) {
            if !window.isValid {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                    .accessibilityLabel("Shorter than \(AllowedWindow.minimumMinutes) minutes")
            }
            TextField("Name", text: $window.name)
            DatePicker("From", selection: $window.start.timeOfDay, displayedComponents: .hourAndMinute)
                .labelsHidden()
            Text("–")
                .foregroundStyle(.secondary)
            DatePicker("To", selection: $window.end.timeOfDay, displayedComponents: .hourAndMinute)
                .labelsHidden()
        }
    }
}

private extension Binding<Int> {
    /// Edits minutes since midnight with a time picker.
    var timeOfDay: Binding<Date> {
        Binding<Date>(
            get: {
                Calendar.current.date(
                    bySettingHour: wrappedValue / 60, minute: wrappedValue % 60, second: 0, of: .now
                ) ?? .now
            },
            set: { wrappedValue = Blocker.minuteOfDay($0) }
        )
    }
}

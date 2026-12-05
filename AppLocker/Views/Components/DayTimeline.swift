import SwiftUI

/// A 24-hour bar with the allowed windows filled in and a marker for the current time.
struct DayTimeline: View {
    let windows: [AllowedWindow]
    var now: Date?
    var barHeight: CGFloat = 14

    var body: some View {
        VStack(spacing: 6) {
            GeometryReader { proxy in
                let width = proxy.size.width
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color(.tertiarySystemFill))
                    // Identified by position: two windows can have the same times.
                    ForEach(Array(segments.enumerated()), id: \.offset) { _, segment in
                        RoundedRectangle(cornerRadius: barHeight / 3)
                            .fill(.blue)
                            .frame(width: width * segment.length)
                            .offset(x: width * segment.start)
                    }
                    if let now {
                        Capsule()
                            .fill(.primary)
                            .frame(width: 3, height: barHeight + 8)
                            .offset(x: width * Self.fraction(of: now) - 1.5)
                    }
                }
            }
            .frame(height: barHeight)

            HStack {
                Text("00")
                Spacer()
                Text("06")
                Spacer()
                Text("12")
                Spacer()
                Text("18")
                Spacer()
                Text("24")
            }
            .font(.caption2)
            .monospacedDigit()
            .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    /// One segment per window, two for a window that runs past midnight. Values are fractions of a day.
    private var segments: [Segment] {
        let day = Double(AllowedWindow.minutesPerDay)
        return windows.flatMap { window -> [Segment] in
            let start = Double(window.start) / day
            let end = Double(window.end) / day
            return window.start <= window.end
                ? [Segment(start: start, length: end - start)]
                : [Segment(start: start, length: 1 - start), Segment(start: 0, length: end)]
        }
    }

    private var accessibilityText: String {
        windows.isEmpty ? "No allowed windows" : "Allowed " + windows.map(\.label).joined(separator: ", ")
    }

    private static func fraction(of date: Date) -> Double {
        Double(Blocker.minuteOfDay(date)) / Double(AllowedWindow.minutesPerDay)
    }

    private struct Segment {
        let start: Double
        let length: Double
    }
}

#Preview {
    DayTimeline(windows: LockSettings().windows, now: .now)
        .padding()
}

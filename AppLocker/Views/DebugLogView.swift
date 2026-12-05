#if DEBUG
import SwiftUI

/// The shared debug log, newest first. Debug builds only.
struct DebugLogView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var entries: [String] = []

    var body: some View {
        List {
            // Identified by position: the same line can appear twice in one second.
            ForEach(Array(entries.enumerated().reversed()), id: \.offset) { _, entry in
                Text(entry).font(.caption.monospaced())
            }
        }
        .overlay {
            if entries.isEmpty {
                ContentUnavailableView("No log entries", systemImage: "text.alignleft")
            }
        }
        .navigationTitle("Debug log")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Clear", role: .destructive) {
                    DebugLog.clear()
                    entries = []
                }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Done") { dismiss() }
            }
        }
        .refreshable { entries = DebugLog.entries() }
        .onAppear { entries = DebugLog.entries() }
    }
}
#endif

import SwiftUI

/// The NFC tags that unlock blocking: identify, rename, reorder, add and delete.
struct TagsView: View {
    @Environment(AppModel.self) private var model
    @State private var keyBeingRenamed: NFCKey?
    @State private var newName = ""

    var body: some View {
        let keys = model.settings.nfcKeys

        List {
            if !keys.isEmpty {
                Section {
                    Button {
                        Task { await model.identifyKey() }
                    } label: {
                        // Not a Label: in a List its icon gets a fixed-width column, which pushes it off center.
                        HStack(spacing: 8) {
                            Image(systemName: "magnifyingglass")
                            Text("Identify a tag")
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .disabled(!model.isNFCAvailable)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                }
            }

            Section {
                ForEach(keys) { key in
                    TagRow(key: key, isIdentified: model.identifiedKeyID == key.id) {
                        startRenaming(key)
                    }
                    .disabled(model.isLocked)
                    .deleteDisabled(model.isLocked)
                    .moveDisabled(model.isLocked)
                }
                .onDelete { model.settings.nfcKeys.remove(atOffsets: $0) }
                // Touch and hold a row, then drag it.
                .onMove { model.settings.nfcKeys.move(fromOffsets: $0, toOffset: $1) }

                if model.canAddKey {
                    Button(keys.isEmpty ? "Register NFC tag" : "Add another tag", systemImage: "plus.circle.fill") {
                        Task {
                            if let key = await model.registerKey() {
                                startRenaming(key)
                            }
                        }
                    }
                    .disabled(model.isLocked || !model.isNFCAvailable)
                }

                if let error = model.nfcError {
                    Text(error).foregroundStyle(.red)
                }
            } header: {
                Text("\(keys.count) of \(LockSettings.maxNFCKeys) tags")
            } footer: {
                Text(footer(isEmpty: keys.isEmpty))
            }
        }
        .navigationTitle("NFC tags")
        .alert("Rename tag", isPresented: isRenaming, presenting: keyBeingRenamed) { key in
            TextField("Name", text: $newName)
            Button("Save") { model.rename(key, to: newName) }
            Button("Cancel", role: .cancel) {}
        }
    }

    private var isRenaming: Binding<Bool> {
        Binding(
            get: { keyBeingRenamed != nil },
            set: { if !$0 { keyBeingRenamed = nil } }
        )
    }

    private func startRenaming(_ key: NFCKey) {
        newName = key.name
        keyBeingRenamed = key
    }

    private func footer(isEmpty: Bool) -> String {
        isEmpty
            ? "Register an NFC tag (sticker, card or key fob) to turn blocking on. Turning it off will require scanning a registered tag."
            : "Scan any of these tags to turn blocking off or change settings. Tap a tag to rename it, touch and hold to reorder, swipe left to delete."
    }
}

private struct TagRow: View {
    let key: NFCKey
    let isIdentified: Bool
    let rename: () -> Void

    var body: some View {
        Button(action: rename) {
            Label {
                HStack {
                    Text(key.displayName)
                        .foregroundStyle(key.name.isEmpty ? .secondary : .primary)
                    Spacer()
                    if isIdentified {
                        Text("Scanned")
                            .font(.caption.bold())
                            .foregroundStyle(.tint)
                    }
                }
            } icon: {
                Image(systemName: "wave.3.right.circle.fill")
            }
        }
        .listRowBackground(isIdentified ? Color.accentColor.opacity(0.2) : nil)
        .accessibilityHint("Renames the tag")
    }
}

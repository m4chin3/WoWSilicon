import SwiftUI

struct ManageProfilesView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var rows: [ProfileRow]
    @State private var saveError: String?
    @State private var pendingRemoval: ProfileRow?
    @State private var removedIDs: Set<String> = []
    let currentID: String
    let onSave: ([ProfileRow], Set<String>) throws -> Void

    init(rows: [ProfileRow], currentID: String, onSave: @escaping ([ProfileRow], Set<String>) throws -> Void) {
        _rows = State(initialValue: rows)
        self.currentID = currentID
        self.onSave = onSave
    }

    private var invalidName: Bool { rows.contains { $0.trimmedName.isEmpty } }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Manage Profiles").font(.title2.bold())
            Text("Drag to reorder. Duplicates share game files and keep separate launcher settings.")
                .foregroundStyle(.secondary)
            if rows.isEmpty {
                Text("Save to remove all profiles and return to the creation screen.")
                    .foregroundStyle(.secondary)
            }
            List {
                ForEach($rows) { $row in
                    HStack(spacing: 10) {
                        Image(systemName: "line.3.horizontal")
                            .foregroundStyle(.secondary)
                            .accessibilityHidden(true)
                        GameIconView()
                        VStack(alignment: .leading, spacing: 3) {
                            TextField("Profile name", text: $row.name)
                                .textFieldStyle(.roundedBorder)
                                .accessibilityLabel("Profile name for \(row.client)")
                            Text(row.client).font(.caption)
                                .lineLimit(1)
                                .foregroundStyle(.secondary)
                        }
                        if row.id == currentID {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(Color.accentColor)
                                .help("Current profile")
                        }
                        HStack(spacing: 6) {
                            moveButton(row, up: true)
                            moveButton(row, up: false)
                            Button {
                                guard let index = rows.firstIndex(where: { $0.id == row.id }) else { return }
                                let copy = row.duplicate(among: rows)
                                rows.insert(copy, at: index + 1)
                            } label: {
                                Image(systemName: "plus.square.on.square").frame(width: 24)
                            }
                            .disabled(row.trimmedName.isEmpty)
                            .help("Duplicate profile")
                            .accessibilityLabel("Duplicate \(row.name)")
                            Button(role: .destructive) {
                                pendingRemoval = row
                            } label: {
                                Image(systemName: "trash").frame(width: 24)
                            }
                            .help("Remove profile")
                            .accessibilityLabel("Remove \(row.name)")
                        }
                    }
                    .buttonStyle(.borderless)
                    .padding(.vertical, 5)
                }
                .onMove { rows.move(fromOffsets: $0, toOffset: $1) }
            }
            .listStyle(.bordered)
            .frame(height: min(310, CGFloat(rows.count) * 64 + 12))

            if invalidName {
                Text("Enter a name for every profile.").foregroundStyle(.red)
            } else if let saveError {
                Text(saveError).foregroundStyle(.red)
            }

            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save") {
                    do {
                        try onSave(rows, removedIDs)
                        dismiss()
                    } catch {
                        saveError = error.localizedDescription
                    }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(invalidName)
            }
        }
        .padding(24)
        .frame(width: 630)
        .alert("Remove Profile?", isPresented: Binding(
            get: { pendingRemoval != nil },
            set: { if !$0 { pendingRemoval = nil } }
        ), presenting: pendingRemoval) { row in
            Button("Cancel", role: .cancel) {}
            Button("Remove", role: .destructive) {
                if row.sourceID == nil { removedIDs.insert(row.id) }
                rows.removeAll { $0.id == row.id }
            }
        } message: { row in
            Text("Saving will remove “\(row.name)” and its launcher settings. Game files and Wine bottles will stay in place.")
        }
    }

    private func moveButton(_ row: ProfileRow, up: Bool) -> some View {
        Button {
            guard let index = rows.firstIndex(where: { $0.id == row.id }) else { return }
            let target = index + (up ? -1 : 1)
            if rows.indices.contains(target) { rows.swapAt(index, target) }
        } label: {
            Image(systemName: up ? "chevron.up" : "chevron.down")
                .frame(width: 18, height: 20)
        }
        .disabled(row.id == (up ? rows.first?.id : rows.last?.id))
        .help(up ? "Move up" : "Move down")
        .accessibilityLabel("Move \(row.name) \(up ? "up" : "down")")
    }
}

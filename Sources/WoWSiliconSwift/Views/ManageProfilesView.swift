import SwiftUI

struct ManageProfilesView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var rows: [ProfileRow]
    @State private var saveError: String?
    let currentID: String
    let onSave: ([ProfileRow]) throws -> Void

    init(rows: [ProfileRow], currentID: String, onSave: @escaping ([ProfileRow]) throws -> Void) {
        _rows = State(initialValue: rows)
        self.currentID = currentID
        self.onSave = onSave
    }

    private var visibleCount: Int { rows.filter { !$0.hidden }.count }
    private var invalidName: Bool { rows.contains { $0.trimmedName.isEmpty } }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Manage Profiles").font(.title2.bold())
            Text("Edit names, drag rows to reorder, or use the eye to hide built-in profiles.")
                .foregroundStyle(.secondary)
            List {
                ForEach($rows) { $row in
                    HStack(spacing: 10) {
                        Image(systemName: "line.3.horizontal")
                            .foregroundStyle(.secondary)
                            .accessibilityHidden(true)
                        TextField("Profile name", text: $row.name)
                            .textFieldStyle(.roundedBorder)
                            .accessibilityLabel("Profile name for \(row.client)")
                        if row.id == currentID {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(Color.accentColor)
                                .help("Current profile")
                        }
                        Text(row.client).font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                            .frame(width: 52, alignment: .trailing)
                        HStack(spacing: 6) {
                            moveButton(row, up: true)
                            moveButton(row, up: false)
                        }
                        Group {
                            if row.isDefault {
                                Button { row.hidden.toggle() } label: {
                                    Image(systemName: row.hidden ? "eye.slash" : "eye")
                                }
                                .disabled(!row.hidden && visibleCount == 1)
                                .help(row.hidden ? "Show in profile menu" : "Hide from profile menu")
                                .accessibilityLabel(row.hidden ? "Show \(row.name)" : "Hide \(row.name)")
                            } else {
                                Color.clear.frame(height: 1)
                            }
                        }.frame(width: 26)
                    }
                    .buttonStyle(.borderless)
                    .padding(.vertical, 5)
                }
                .onMove { rows.move(fromOffsets: $0, toOffset: $1) }
            }
            .listStyle(.bordered)
            .frame(height: min(350, CGFloat(rows.count) * 48 + 12))

            if invalidName {
                Text("Enter a name for every profile.").foregroundStyle(.red)
            } else if let saveError {
                Text(saveError).foregroundStyle(.red)
            } else if rows.contains(where: { $0.id == currentID && $0.hidden }),
                      let first = rows.first(where: { !$0.hidden }) {
                Text("Saving will select \(first.name).").lineLimit(1).foregroundStyle(.secondary)
            } else {
                Text("Hidden profiles stay here with their settings intact.").foregroundStyle(.secondary)
            }

            HStack {
                Button("Show All") {
                    for index in rows.indices { rows[index].hidden = false }
                }.disabled(visibleCount == rows.count)
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save") {
                    do {
                        try onSave(rows)
                        dismiss()
                    } catch {
                        saveError = error.localizedDescription
                    }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(invalidName || visibleCount == 0)
            }
        }
        .padding(24)
        .frame(width: 580)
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

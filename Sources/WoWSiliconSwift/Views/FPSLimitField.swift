import SwiftUI

/// The FPS limits that Wrath and MoP accept: 0 for no limit, otherwise 8 or more.
enum FPSLimit {
    static let range = 8...1000
    static let help = "Type a number or use the arrows. Leave it empty for the game’s own value. 0 means no limit."

    static func isValid(_ limit: Int) -> Bool { limit == 0 || range.contains(limit) }

    /// Both games raise 1 to 7 to 8, so show what they will really use.
    static func normalized(_ limit: Int) -> Int {
        limit <= 0 ? 0 : min(max(limit, range.lowerBound), range.upperBound)
    }

    /// Moves to the next multiple of 5. Without a limit to step from, begins at `start`.
    static func step(_ limit: Int?, up: Bool, start: Int) -> Int {
        guard limit != 0 else { return normalized(start) }
        let limit = limit ?? start
        return max(range.lowerBound, normalized(up ? (limit / 5 + 1) * 5 : (limit - 1) / 5 * 5))
    }
}

struct FPSLimitField: View {
    let title: String
    @Binding var limit: Int?
    let prompt: String
    let start: Int
    @State private var text = ""
    @FocusState private var isFocused: Bool

    var body: some View {
        GraphicsSettingRow(title: title) {
            if limit == 0 {
                Text("No limit").font(.caption).foregroundStyle(.secondary)
            }
            HStack(spacing: 4) {
                TextField(title, text: $text, prompt: Text(prompt))
                    .textFieldStyle(.roundedBorder)
                    .multilineTextAlignment(.trailing)
                    .monospacedDigit()
                    .frame(width: 110)
                    .focused($isFocused)
                    .onSubmit(save)
                Stepper(title) { step(up: true) } onDecrement: { step(up: false) }
            }
            .labelsHidden()
        }
        .onAppear { showLimit() }
        .onChange(of: limit) { showLimit() }
        .onChange(of: isFocused) { if !isFocused { save() } }
        .onDisappear(perform: save)
    }

    private var typed: String { text.trimmingCharacters(in: .whitespaces) }

    private func showLimit() { text = limit.map(String.init) ?? "" }

    // Not on every key press, since each change is written to the game's settings.
    private func save() {
        if typed.isEmpty {
            if limit != nil { limit = nil }
        } else if let value = Int(typed).map(FPSLimit.normalized), value != limit {
            limit = value
        }
        showLimit()
    }

    private func step(up: Bool) {
        limit = FPSLimit.step(typed.isEmpty ? nil : Int(typed) ?? limit, up: up, start: start)
    }
}

struct FPSLimitHelp: View {
    var body: some View {
        Text(FPSLimit.help)
            .font(.caption)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 12)
            .padding(.bottom, 8)
    }
}

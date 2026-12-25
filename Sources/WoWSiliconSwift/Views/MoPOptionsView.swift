import SwiftUI
import AppKit

struct MoPGeneralSection: View {
    @ObservedObject var viewModel: MainDashboardViewModel
    private let home = FileManager.default.homeDirectoryForCurrentUser

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle("Clear WDB cache before launch", isOn: viewModel.boolBinding(\.autoDeleteWdb))
                .toggleStyle(.switch)
            Divider().padding(.vertical, 4)
            VStack(alignment: .leading, spacing: 8) {
                Text("Wine Bottle").font(.headline)
                Text(home.appendingPathComponent("WoWSilicon-MoP").path)
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                Button("Show in Finder") {
                    NSWorkspace.shared.open(home.appendingPathComponent("WoWSilicon-MoP"))
                }
                Text("PandaSilicon creates a separate 64-bit bottle on first launch.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Divider().padding(.vertical, 4)
            VStack(alignment: .leading, spacing: 8) {
                Text("Whitemane Rebuffed · Mists of Pandaria 5.4.8").font(.headline)
                HStack(spacing: 10) {
                    Button("Open Game Folder", action: viewModel.openGameDirectory)
                        .disabled(!viewModel.canOpenGameDirectory)
                    Button("Open Logs") {
                        NSWorkspace.shared.open(home.appendingPathComponent("Library/Logs/Whitemane-MoP"))
                    }
                }
            }
            Divider().padding(.vertical, 4)
            AppOptionsSection()
        }
        .buttonStyle(.bordered)
    }
}

struct MoPGameSettings: View {
    let page: MoPOptions.Page
    let game: URL?
    @Binding var options: MoPOptions
    @State private var gameValues: [String: MoPOptions.GameValue] = [:]

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            switch page {
            case .graphics:
                GroupBox("Graphics Backend") {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("WineD3D · Direct3D 9").fontWeight(.medium)
                        Text("PandaSilicon uses this renderer for the 64-bit Whitemane client.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                GroupBox("Display") {
                    VStack(spacing: 0) {
                        GraphicsSettingRow(title: "Window Mode") {
                            Picker("Window Mode", selection: $options.isWindowed) {
                                Text("Borderless").tag(false)
                                Text("Windowed").tag(true)
                            }
                            .labelsHidden()
                            .fixedSize()
                        }
                        Divider()
                        GraphicsSettingRow(title: "Resolution") {
                            if options.isWindowed {
                                Picker("Resolution", selection: $options.window) {
                                    ForEach(MoPOptions.Window.sizes, id: \.self) { size in
                                        Text(size.resolution).tag(size)
                                    }
                                }
                                .labelsHidden()
                                .fixedSize()
                                .help("Windowed sizes apply when they fit the display.")
                            } else {
                                Text("Current display").foregroundStyle(.secondary)
                            }
                        }
                        Divider()
                        rows(MoPOptions.display)
                        ForEach(MoPOptions.fpsLimits) { control in
                            Divider()
                            fpsLimit(control)
                        }
                        FPSLimitHelp()
                    }
                }
                GroupBox("Quality") { rows(MoPOptions.quality) }
                GroupBox("Distance & Environment") { sliders(MoPOptions.distance) }
            case .audio:
                GroupBox("Game Audio") { rows(MoPOptions.sound) }
                GroupBox("Volume") { sliders(MoPOptions.volumes) }
            }
            resetRow
        }
        .task(id: game) {
            gameValues = [:]
            guard let game else { return }
            let values = await Task.detached { MoPOptions.gameValues(in: game) }.value
            if !Task.isCancelled { gameValues = values }
        }
    }

    private func selection(_ control: MoPOptions.Control) -> Binding<String> {
        Binding(
            get: {
                guard let value = options.selections[control.id], control.accepts(value) else { return "" }
                return value
            },
            set: { options.selections[control.id] = $0.isEmpty ? nil : $0 }
        )
    }

    private func fpsLimit(_ control: MoPOptions.Control) -> some View {
        let text = selection(control)
        let game = gameValues[control.id]?.label
        return FPSLimitField(
            title: control.title,
            limit: Binding(get: { Int(text.wrappedValue) }, set: { text.wrappedValue = $0.map(String.init) ?? "" }),
            prompt: game.map { "Game · \($0)" } ?? "In Game",
            start: game.flatMap(Int.init) ?? (control.id == "maxFPS" ? 100 : 30)
        )
    }

    private func picker(_ control: MoPOptions.Control) -> some View {
        Picker(control.title, selection: selection(control)) {
            Text(gameValues[control.id].map { "Game · \($0.label)" } ?? "In Game").tag("")
            ForEach(control.values.indices, id: \.self) { index in
                Text(control.labels[index]).tag(control.values[index])
            }
        }
        .labelsHidden()
    }

    private func rows(_ controls: [MoPOptions.Control]) -> some View {
        VStack(spacing: 0) {
            ForEach(controls) { control in
                if control.id != controls.first?.id { Divider() }
                GraphicsSettingRow(title: control.title) {
                    if control.labels == MoPOptions.toggle {
                        picker(control).pickerStyle(.segmented).frame(width: 238)
                    } else {
                        picker(control).fixedSize()
                    }
                }
            }
        }
    }

    private func sliders(_ controls: [MoPOptions.Control]) -> some View {
        VStack(spacing: 0) {
            ForEach(controls) { control in
                if control.id != controls.first?.id { Divider() }
                let binding = selection(control)
                let index = control.values.firstIndex(of: binding.wrappedValue)
                GraphicsSliderRow(
                    title: control.title, label: index.map { control.labels[$0] } ?? gameValues[control.id]?.label ?? "In Game",
                    value: Binding(
                        get: { Double(control.values.firstIndex(of: binding.wrappedValue) ?? gameValues[control.id]?.index ?? 0) },
                        set: { binding.wrappedValue = control.values[Int($0.rounded())] }
                    ),
                    range: 0...Double(control.values.count - 1), step: 1
                ) {
                    picker(control).controlSize(.small).fixedSize()
                }
            }
        }
    }

    private var resetRow: some View {
        HStack(spacing: 12) {
            Text("Game values come from Config.wtf. Changes apply on the next launch.")
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer()
            Button("Restore Defaults") {
                var updated = options
                updated.restoreDefaults(for: page)
                options = updated
            }
            Button("Clear Overrides") {
                var updated = options
                for control in page.controls { updated.selections.removeValue(forKey: control.id) }
                options = updated
            }
            .disabled(!page.controls.contains { options.selections[$0.id] != nil })
        }
    }
}

struct MoPAudioDeviceControls: View {
    @ObservedObject var viewModel: MainDashboardViewModel
    @State private var devices: WineAudioSnapshot?
    @State private var loading = false
    @State private var deviceError: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                devicePicker("Output", devices?.outputs ?? [], viewModel.stringBinding(\.audioOutputDeviceID))
                Button(action: refreshDevices) {
                    ZStack {
                        Image(systemName: "arrow.clockwise").opacity(loading ? 0 : 1)
                        if loading { ProgressView().controlSize(.small) }
                    }
                }
                .buttonStyle(.bordered)
                .disabled(loading || viewModel.isMoPRunning)
                .help("Refresh audio devices")
                .accessibilityLabel("Refresh audio devices")
            }
            devicePicker("Input", devices?.inputs ?? [], viewModel.stringBinding(\.audioInputDeviceID))
            if let deviceError {
                Text(deviceError).font(.caption).foregroundStyle(.red)
            } else {
                Text("Quit MoP before refreshing devices. Audio changes apply on the next launch.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func devicePicker(_ label: String, _ choices: [WineAudioOutputDevice], _ binding: Binding<String>) -> some View {
        HStack(spacing: 10) {
            Text("Audio \(label)").font(.headline).frame(width: 120, alignment: .leading)
            AudioDevicePopUpButton(
                selection: binding,
                systemTitle: "Follow macOS System \(label)",
                devices: choices,
                selectedDeviceIsUnavailable: !choices.contains { $0.id == binding.wrappedValue },
                unavailableTitle: devices == nil ? "Saved device" : "Previously selected device (unavailable)"
            )
            .frame(width: 300, height: 28)
            .disabled(loading)
            Spacer()
        }
    }

    private func refreshDevices() {
        guard let game = viewModel.currentVersion?.gameDirectoryURL, let resources = Bundle.main.resourceURL else {
            deviceError = "Choose your game folder first."
            return
        }
        loading = true
        deviceError = nil
        Task {
            defer { loading = false }
            do {
                devices = try await Task.detached { [resources, game] in
                    let env = MoPEnvironment(home: FileManager.default.homeDirectoryForCurrentUser,
                                             resources: resources, game: game)
                    return try env.audioSnapshot()
                }.value
            } catch { deviceError = error.localizedDescription }
        }
    }
}

struct MoPRuntimeStatus: View {
    let version: GameVersion?
    private var status: String {
        guard let game = version?.gameDirectoryURL, let resources = Bundle.main.resourceURL else {
            return "Choose your MoP game folder first."
        }
        let env = MoPEnvironment(home: FileManager.default.homeDirectoryForCurrentUser, resources: resources, game: game)
        do {
            try env.validate()
            return try env.prefixReady() ? "Ready" : "Bottle will be created on first launch."
        } catch { return error.localizedDescription }
    }

    var body: some View {
        LabeledContent("MoP client, bundled Wine and window helper", value: status)
    }
}

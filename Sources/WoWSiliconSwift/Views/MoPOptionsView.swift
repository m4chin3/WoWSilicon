import SwiftUI
import AppKit

struct MoPOptionsView: View {
    enum Page { case general, graphics, audio }
    let page: Page
    @Binding var options: MoPOptions
    @ObservedObject var viewModel: MainDashboardViewModel
    @State private var devices: WineAudioSnapshot?
    @State private var loading = false
    @State private var deviceError: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            switch page {
            case .general:
                GroupBox("Whitemane Rebuffed · Mists of Pandaria 5.4.8") {
                    VStack(alignment: .leading, spacing: 12) {
                        LabeledContent("Wine bottle", value: "~/WoWSilicon-MoP · 64-bit")
                        LabeledContent("Renderer", value: "Direct3D 9 · WineD3D")
                        Toggle("Clear WDB cache before launch", isOn: viewModel.boolBinding(\.autoDeleteWdb))
                        HStack {
                            Button("Open Game Folder") { viewModel.openGameDirectory() }
                                .disabled(!viewModel.canOpenGameDirectory)
                            Button("Open Wine Bottle") {
                                NSWorkspace.shared.open(FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("WoWSilicon-MoP"))
                            }
                            Button("Open Logs") {
                                NSWorkspace.shared.open(FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/Whitemane-MoP"))
                            }
                            Button("About This Build") { LocalBuild.showInfo() }
                        }
                    }.padding(8)
                }
                windowPicker
                Text("Use Graphics and Audio to override game settings for this profile. Changes apply on the next launch.")
                    .font(.callout).foregroundStyle(.secondary)
            case .graphics:
                windowPicker
                controls("Display", MoPOptions.display)
                controls("Quality", MoPOptions.quality)
                controls("Distance and environment", MoPOptions.distance)
                resetRow(MoPOptions.display + MoPOptions.quality + MoPOptions.distance)
            case .audio:
                GroupBox("Wine audio") {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            devicePicker("Output", devices?.outputs ?? [], viewModel.stringBinding(\.audioOutputDeviceID))
                            devicePicker("Input", devices?.inputs ?? [], viewModel.stringBinding(\.audioInputDeviceID))
                            Button(loading ? "Loading…" : "Refresh devices") { refreshDevices() }
                                .disabled(loading || viewModel.isMoPRunning)
                        }
                        if let deviceError {
                            Text(deviceError).font(.caption).foregroundStyle(.red)
                        }
                        Toggle("Spatialize stereo", isOn: viewModel.boolBinding(\.spatializeStereo))
                        Toggle("Normalize audio", isOn: viewModel.boolBinding(\.normalizeAudio))
                        Text("Refresh devices with MoP closed to list the inputs and outputs in its Wine bottle.")
                            .font(.caption).foregroundStyle(.secondary)
                    }.frame(maxWidth: .infinity, alignment: .leading).padding(8)
                }
                controls("Game audio", MoPOptions.audio)
                resetRow(MoPOptions.audio)
            }
        }
    }

    private func devicePicker(_ label: String, _ choices: [WineAudioOutputDevice], _ binding: Binding<String>) -> some View {
        Picker(label, selection: binding) {
            Text("System default").tag("")
            if !binding.wrappedValue.isEmpty && !choices.contains(where: { $0.id == binding.wrappedValue }) {
                Text("Saved device").tag(binding.wrappedValue)
            }
            ForEach(choices) { device in Text(device.name).tag(device.id) }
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

    private var windowPicker: some View {
        Picker("Window mode", selection: $options.window) {
            ForEach(MoPOptions.Window.allCases, id: \.self) { mode in Text(mode.rawValue).tag(mode) }
        }
        .pickerStyle(.menu)
        .frame(maxWidth: 420)
        .help("The window helper applies the selected size when it fits the display.")
    }

    private func controls(_ heading: String, _ controls: [MoPOptions.Control]) -> some View {
        GroupBox(heading) {
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 9) {
                ForEach(controls) { control in
                    HStack {
                        Text(control.title)
                        Spacer()
                        Picker(control.title, selection: Binding(
                            get: { options.selections[control.id] ?? "" },
                            set: { options.selections[control.id] = $0.isEmpty ? nil : $0 }
                        )) {
                            Text("In game").tag("")
                            ForEach(control.values.indices, id: \.self) { i in
                                Text(control.labels[i]).tag(control.values[i])
                            }
                        }
                        .labelsHidden().frame(width: 146)
                    }.padding(.horizontal, 6)
                }
            }.padding(.vertical, 5)
        }
    }

    private func resetRow(_ controls: [MoPOptions.Control]) -> some View {
        HStack {
            Text("Applied at launch. “In game” keeps the last value in Config.wtf.")
                .font(.caption).foregroundStyle(.secondary)
            Spacer()
            Button("Clear overrides") {
                for control in controls { options.selections.removeValue(forKey: control.id) }
            }.disabled(!controls.contains { options.selections[$0.id] != nil })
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

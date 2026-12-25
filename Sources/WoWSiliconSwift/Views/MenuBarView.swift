import SwiftUI
import AppKit

enum MenuBarItem {
    static let key = "showMenuBarItem"
    static var isEnabled: Bool { UserDefaults.standard.object(forKey: key) as? Bool ?? true }
}

struct MenuBarView: View {
    @ObservedObject var viewModel: MainDashboardViewModel

    var body: some View {
        Text(status)
        Divider()
        ForEach(viewModel.versions) { version in
            Button("Play \(version.displayName)") { viewModel.launchProfile(id: version.id) }
                .disabled(version.gamePath.isEmpty || viewModel.isLaunchBusy
                    || (version.isMoP && (viewModel.isMoPRunning || viewModel.isGameRunning(version))))
        }
        if !viewModel.versions.isEmpty { Divider() }
        ForEach(viewModel.forceQuitTargets) { target in
            Button("Force Quit \(target.name)…") { confirmForceQuit(target) }
                .disabled(viewModel.isForceQuittingWine)
        }
        if !viewModel.forceQuitTargets.isEmpty { Divider() }
        Button("Open WoWSilicon") { MainWindow.show() }
        Button("Check for New Build…") { LocalBuild.checkForNewBuild() }
        Divider()
        Button("Quit WoWSilicon") { NSApp.terminate(nil) }
    }

    private var status: String {
        let running = viewModel.versions.filter(viewModel.isGameRunning).map(\.displayName)
        if !running.isEmpty { return "Running: " + running.joined(separator: ", ") }
        return viewModel.wineProcessCount > 0 ? "Wine is running" : "No game running"
    }

    private func confirmForceQuit(_ target: ForceQuitTarget) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Force Quit \(target.name)?"
        alert.informativeText = "This closes every game in the same Wine bottle. Games in other bottles will keep running."
        alert.addButton(withTitle: "Force Quit").hasDestructiveAction = true
        alert.addButton(withTitle: "Cancel")
        NSApp.activate()
        if alert.runModal() == .alertFirstButtonReturn { viewModel.forceQuitWine(for: target.version) }
    }
}

/// Options for the app itself, shown for every profile.
struct AppOptionsSection: View {
    @AppStorage(MenuBarItem.key) private var showMenuBarItem = true

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("WoWSilicon").font(.headline)
            Toggle("Show in menu bar", isOn: $showMenuBarItem)
                .toggleStyle(.checkbox)
            Text("Play, see what is running and Force Quit without the window. WoWSilicon then stays open when you close its window.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                Button("About This Build") { LocalBuild.showInfo() }
                Button("Check for New Build…") { LocalBuild.checkForNewBuild() }
            }
            .buttonStyle(.bordered)
        }
    }
}

struct ForceQuitTarget: Identifiable {
    let name: String
    let version: GameVersion
    var id: String { version.id }
}

import SwiftUI
import AppKit
import Foundation
import UniformTypeIdentifiers

@main
enum WoWSiliconEntryPoint {
    @MainActor
    static func main() {
        let shortcut = Result { try LaunchShortcut.id(in: CommandLine.arguments) }
        if case .success(nil) = shortcut {
            WoWSiliconSwiftApp.main()
            return
        }
        // A separate, windowless instance launches the game. It never opens the
        // dashboard or changes the profile list.
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        Task { @MainActor in
            do {
                if let id = try shortcut.get() {
                    try await LaunchService.shared.launchFromShortcut(LaunchShortcut.profile(id: id))
                }
            } catch {
                let alert = NSAlert()
                alert.messageText = "Launch Failed"
                alert.informativeText = error.localizedDescription
                app.activate()
                alert.runModal()
            }
            app.terminate(nil)
        }
        app.run()
    }
}

struct WoWSiliconSwiftApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var viewModel = MainDashboardViewModel()
    @AppStorage(MenuBarItem.key) private var showMenuBarItem = true

    var body: some Scene {
        Window("WoWSilicon", id: "main") {
            MainDashboardView(viewModel: viewModel, wineMigration: viewModel.wineMigration)
                .frame(width: windowWidth, height: windowHeight)
                .background(WindowConfigurator(
                    title: "WoWSilicon v\(appVersion)",
                    width: windowWidth,
                    height: windowHeight
                ))
                .registerEnvironmentValues(viewModel)
                .onAppear {
                    appDelegate.firstWindowDidAppear()
                    viewModel.startWineProfileMigrationIfNeeded()
                    configureApplication()
                }
        }
        .windowResizability(.contentSize)
        .windowToolbarStyle(.unifiedCompact)
        .windowStyle(.hiddenTitleBar)
        .commands {
            CommandGroup(after: .appInfo) {
                Button("About This Build") {
                    LocalBuild.showInfo()
                }
                Button("Check for New Build…") {
                    LocalBuild.checkForNewBuild()
                }
            }
        }

        MenuBarExtra(isInserted: $showMenuBarItem) {
            MenuBarView(viewModel: viewModel)
        } label: {
            Image(systemName: viewModel.wineProcessCount > 0 ? "gamecontroller.fill" : "gamecontroller")
                .accessibilityLabel("WoWSilicon")
        }
    }

    private func configureApplication() {
        if let image = turtleIconImage() {
            NSApplication.shared.applicationIconImage = image
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var appLaunchInterval: LaunchPerformanceInterval? = LaunchPerformance.beginAppLaunch()

    func firstWindowDidAppear() {
        guard let appLaunchInterval else { return }
        LaunchPerformance.endAppLaunch(appLaunchInterval)
        self.appLaunchInterval = nil
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        .terminateNow
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        !MenuBarItem.isEnabled
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        guard let window = MainWindow.current, !window.isVisible else { return true }
        MainWindow.show()
        return false
    }
}

#Preview {
    MainDashboardView(
        viewModel: .preview,
        wineMigration: MainDashboardViewModel.preview.wineMigration
    )
        .fixedSize()
}

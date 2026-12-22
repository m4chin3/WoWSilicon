import SwiftUI
import AppKit
import Foundation
import UniformTypeIdentifiers

@main
enum WoWSiliconEntryPoint {
    @MainActor
    static func main() {
        let arguments = CommandLine.arguments
        guard let index = arguments.firstIndex(of: MoPShortcut.argument) else {
            WoWSiliconSwiftApp.main()
            return
        }
        // A separate, windowless instance runs the usual MoP launch path. It
        // never opens the dashboard or reads/writes the active profile list.
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        Task { @MainActor in
            do {
                guard arguments.indices.contains(index + 1), let id = UUID(uuidString: arguments[index + 1]) else {
                    throw SetupError("Invalid MoP shortcut. Create the shortcut again in WoWSilicon.")
                }
                let profile = try MoPShortcut.profile(id: id)
                try await LaunchService.shared.launch(version: profile)
            } catch {
                let alert = NSAlert()
                alert.messageText = "MoP Launch Failed"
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
            }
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
}

#Preview {
    MainDashboardView(
        viewModel: .preview,
        wineMigration: MainDashboardViewModel.preview.wineMigration
    )
        .fixedSize()
}

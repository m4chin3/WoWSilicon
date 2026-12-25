import SwiftUI
import AppKit

struct MainDashboardView: View {
    @ObservedObject var viewModel: MainDashboardViewModel
    @ObservedObject var wineMigration: WineMigrationViewModel
    @State private var gameIcon: NSImage?
    @State private var showOptionsSheet = false
    @State private var showProfileManager = false
    @State private var showAddVersionSheet = false
    @State private var showPatchAlert = false
    @State private var patchAlertTitle = "Patching"
    @State private var patchAlertMessage = ""
    @State private var vanillaTweaksAlert = false
    @State private var versionMismatchAlert = false
    @State private var existingWineAlert = false
    @State private var troubleshootingViewModel: TroubleshootingViewModel?
    @State private var addonManagerViewModel: AddonManagerViewModel?
    @State private var modManagerViewModel: ModManagerViewModel?

    @ViewBuilder
    private var dashboardContent: some View {
        if viewModel.versions.isEmpty {
            ContentUnavailableView {
                Label("Create your first profile", systemImage: "person.crop.circle.badge.plus")
            } description: {
                Text("Choose a template and name your profile to get started.")
            } actions: {
                Button("Create Profile…") { showAddVersionSheet = true }
                    .buttonStyle(.borderedProminent)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            VStack(spacing: 0) {
                HeaderView(
                    title: viewModel.versionDisplayName,
                    subtitle: viewModel.currentVersion?.clientDescription ?? "",
                    versions: viewModel.versions,
                    currentVersionID: viewModel.currentVersionID,
                    onSelectVersion: viewModel.selectVersion,
                    onAddVersion: { showAddVersionSheet = true },
                    onManageProfiles: { showProfileManager = true },
                    wantsLauncher: viewModel.currentVersionWantsLauncher,
                    hasLauncher: viewModel.currentVersionHasLauncher,
                    launcherName: viewModel.currentVersionLauncherName,
                    isLauncherLoading: viewModel.isLauncherLoading,
                    onOpenLauncher: viewModel.launchThirdPartyLauncher,
                    onInstallLauncher: viewModel.installLauncher,
                    wineProcessCount: viewModel.wineProcessCount,
                    isForceQuittingWine: viewModel.isForceQuittingWine,
                    onForceQuitWine: viewModel.forceQuitWine
                )
                .padding(.top, 24)
                .padding(.horizontal, 32)

                MainContentView(
                    isMoP: viewModel.currentVersion?.isMoP == true,
                    gamePathLabel: viewModel.currentVersion?.isWorldOfWarcraft == false ? "Executable:" : "Game Path:",
                    gamePatchLabel: viewModel.currentVersion?.isWorldOfWarcraft == false ? "D3D9 Patch:" : "Game Patch:",
                    gameStatus: viewModel.gamePathStatus,
                    gamePatchStatus: viewModel.gamePatchStatus,
                    onSelectGamePath: viewModel.selectGamePath,
                    onOpenGamePath: viewModel.openGameDirectory,
                    canOpenGamePath: viewModel.canOpenGameDirectory,
                    onClearGamePath: viewModel.clearGamePath,
                    canClearGamePath: viewModel.canClearGamePath,
                    isGamePatched: viewModel.isGamePatched,
                    isGamePatchActionable: viewModel.isGamePatchActionable,
                    isGameOperationInProgress: viewModel.isGameOperationInProgress,
                    onPatchGame: viewModel.patchGame,
                    onUnpatchGame: viewModel.unpatchGame,
                    wantsLauncher: viewModel.currentVersionWantsLauncher,
                    launcherPathStatus: viewModel.launcherPathStatus,
                    onSelectLauncherPath: viewModel.selectLauncherPath,
                    onOpenLauncherPath: viewModel.openLauncherDirectory,
                    canOpenLauncherPath: viewModel.canOpenLauncherDirectory,
                    onClearLauncherPath: viewModel.clearLauncherPath,
                    canClearLauncherPath: viewModel.canClearLauncherPath
                )
                .padding(.horizontal, 32)
                .padding(.vertical, 24)
                .frame(minHeight: 0, maxHeight: .infinity)

                BottomBarView(
                    isMoP: viewModel.currentVersion?.isMoP == true,
                    supportsAddons: viewModel.supportsAddons,
                    supportsMods: viewModel.supportsMods,
                    onOptions: { showOptionsSheet = true },
                    onTroubleshooting: {
                        troubleshootingViewModel = TroubleshootingViewModel(
                            context: viewModel.makeTroubleshootingContext(),
                            onGamePathSelected: viewModel.setGamePath
                        )
                    },
                    onAddons: {
                        addonManagerViewModel = AddonManagerViewModel(gamePath: viewModel.currentVersion?.gamePath)
                    },
                    onMods: {
                        guard let version = viewModel.currentVersion else { return }
                        modManagerViewModel = ModManagerViewModel(version: version, supportsDLL: viewModel.supportsMods)
                    },
                    onPlay: viewModel.launchGame,
                    canPlay: viewModel.canLaunch,
                    isRunning: viewModel.isCurrentGameRunning,
                    isBusy: viewModel.isCurrentGameStarting
                        || viewModel.isGameOperationInProgress
                        || viewModel.isForceQuittingWine
                        || viewModel.isCheckingWineProcesses
                        || wineMigration.isMigrationInProgress
                )
                .padding(.horizontal, 32)
                .padding(.bottom, 24)
            }
        }
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            DashboardBackgroundView()
                .ignoresSafeArea()
            dashboardContent
        }
        .onAppear { viewModel.startMonitoringWineProcesses() }
        .sheet(isPresented: $showAddVersionSheet) {
            AddVersionSheet { name, baseID, wantsLauncher in
                showAddVersionSheet = false
                viewModel.addVersion(name: name, baseID: baseID, wantsLauncher: wantsLauncher)
            } onCancel: {
                showAddVersionSheet = false
            }
        }
        .sheet(isPresented: $showProfileManager) {
            ManageProfilesView(rows: viewModel.profileRows,
                               currentID: viewModel.currentVersionID,
                               onSave: viewModel.saveProfileRows)
        }
        .sheet(isPresented: $showOptionsSheet) {
            OptionsView(
                viewModel: viewModel,
                dependencies: viewModel.dependencies,
                wineMigration: wineMigration,
                onClose: { showOptionsSheet = false }
            )
            .frame(width: 780, height: 540)
        }
        .alert(patchAlertTitle, isPresented: $showPatchAlert) {
            Button("OK", role: .cancel) { }
        } message: {
            Text(patchAlertMessage)
        }
        .alert(
            viewModel.crashNotice?.title ?? "",
            isPresented: Binding(get: { viewModel.crashNotice != nil }, set: { if !$0 { viewModel.crashNotice = nil } }),
            presenting: viewModel.crashNotice
        ) { notice in
            Button(notice.isWineLog ? "Open Wine Log" : "Open Error Log") { NSWorkspace.shared.open(notice.log.url) }
            Button("Close", role: .cancel) { }
        } message: { notice in
            Text(notice.message)
        }
        .sheet(item: $troubleshootingViewModel) { vm in
            TroubleshootingView(viewModel: vm) {
                troubleshootingViewModel = nil
            }
        }
        .sheet(item: $addonManagerViewModel) { vm in
            AddonManagerView(viewModel: vm) {
                addonManagerViewModel = nil
            }
        }
        .sheet(item: $modManagerViewModel) { vm in
            ModManagerView(viewModel: vm) {
                modManagerViewModel = nil
            }
        }
        .alert("Migrate Settings?", isPresented: $viewModel.shouldShowMigrationPrompt) {
            Button("Skip", role: .cancel) {
                viewModel.handleMigration(migrate: false)
            }
            Button("Migrate") {
                viewModel.handleMigration(migrate: true)
            }
        } message: {
            Text("A previous TurtleSilicon installation was detected. Would you like to migrate your settings to WoWSilicon?")
        }
        .alert("Copy Existing Wine Bottle?", isPresented: $viewModel.shouldShowWineBottleMigrationPrompt) {
            Button("Start Fresh", role: .cancel) {
                viewModel.handleWineBottleMigration(copyLegacyBottle: false)
            }
            Button("Copy Bottle") {
                viewModel.handleWineBottleMigration(copyLegacyBottle: true)
            }
        } message: {
            Text("An existing ~/.wine bottle was found. WoWSilicon can copy it to ~/WoWSilicon. The original bottle will be kept, so other Wine applications can continue using it.")
        }
        .alert("Rosetta 2 Required", isPresented: $viewModel.shouldShowRosettaInstallPrompt) {
            Button("Not Now", role: .cancel) {
                viewModel.handleRosettaInstallPrompt(install: false)
            }
            Button("Install Rosetta 2") {
                viewModel.handleRosettaInstallPrompt(install: true)
            }
        } message: {
            Text("Rosetta 2 is not installed. WoWSilicon needs it to run Intel components on Apple silicon. Install it before launching a game.")
        }
        .alert("Apply vanilla-tweaks?", isPresented: $vanillaTweaksAlert) {
            Button("Cancel", role: .cancel) {
                viewModel.handleVanillaTweaksConfirmation(apply: false)
            }
            Button("Apply", role: .none) {
                viewModel.handleVanillaTweaksConfirmation(apply: true)
            }
        } message: {
            Text("WoW_tweaked.exe was not found. WoWSilicon can run vanilla-tweaks automatically before launching. Proceed?")
        }
        .alert("Build mismatch detected", isPresented: $versionMismatchAlert) {
            Button("Cancel", role: .cancel) {
                viewModel.handleVersionMismatchConfirmation(regenerate: false)
            }
            Button("Re-generate", role: .none) {
                viewModel.handleVersionMismatchConfirmation(regenerate: true)
            }
        } message: {
            if let data = viewModel.versionMismatchData {
                Text("WoW.exe (\(data.base)) and WoW_tweaked.exe (\(data.tweaked)) have different build numbers.\n\nWould you like to re-generate WoW_tweaked.exe?")
            } else {
                Text("Your tweaked executable is out of sync with WoW.exe. Would you like to re-generate it?")
            }
        }
        .alert("Wine Is Already Running", isPresented: $existingWineAlert) {
            Button("Cancel", role: .cancel) {
                viewModel.handleExistingWineBeforeLaunch(cleanUp: nil)
            }
            Button("Launch Another") {
                viewModel.handleExistingWineBeforeLaunch(cleanUp: false)
            }
            Button("Close and Launch", role: .destructive) {
                viewModel.handleExistingWineBeforeLaunch(cleanUp: true)
            }
        } message: {
            let count = viewModel.wineProcessCount
            let noun = count == 1 ? "process is" : "processes are"
            Text("\(count) Wine-related \(noun) already running. Close and Launch stops only the selected bottle.")
        }
        .onChange(of: viewModel.patchFeedback, initial: true) { _, feedback in
            guard let feedback else { return }
            patchAlertTitle = feedback.title
            patchAlertMessage = feedback.message
            showPatchAlert = true
            viewModel.clearPatchFeedback()
        }
        .onChange(of: viewModel.shouldShowVanillaTweaksPrompt) { _, shouldShow in
            vanillaTweaksAlert = shouldShow
        }
        .onChange(of: viewModel.shouldShowVersionMismatchPrompt) { _, shouldShow in
            versionMismatchAlert = shouldShow
        }
        .onChange(of: viewModel.shouldShowExistingWinePrompt) { _, shouldShow in
            existingWineAlert = shouldShow
        }
        .sheet(isPresented: Binding.constant(viewModel.isApplyingVanillaTweaks)) {
            VanillaTweaksLoadingView()
                .interactiveDismissDisabled(true)
        }
        .sheet(isPresented: Binding(
            get: { viewModel.isPatchingOperation },
            set: { _ in }
        )) {
            PatchingLoadingView()
                .interactiveDismissDisabled(true)
        }
        .environment(\.sharedGameIcon, gameIcon)
        .task(id: viewModel.versions.map(\.gamePath)) {
            guard gameIcon == nil else { return }
            let versions = viewModel.versions
            let data = await Task.detached(priority: .utility) {
                SharedGameIcon.load(from: versions)
            }.value
            guard !Task.isCancelled, let data else { return }
            gameIcon = NSImage(data: data)
        }
    }
}

struct PatchingLoadingView: View {
    var body: some View {
        VStack(spacing: 20) {
            ProgressView()
                .scaleEffect(1.5)
                .controlSize(.large)
            
            Text("Patching...")
                .font(.headline)
            
            Text("Please wait while the patch is being applied.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(40)
        .frame(minWidth: 320)
    }
}

struct VanillaTweaksLoadingView: View {
    var body: some View {
        VStack(spacing: 20) {
            ProgressView()
                .scaleEffect(1.5)
                .controlSize(.large)

            Text("Applying vanilla-tweaks...")
                .font(.headline)

            Text("Please wait while vanilla-tweaks is being applied to your game.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(40)
        .frame(minWidth: 320)
    }
}

struct HeaderView: View {
    let title: String
    let subtitle: String
    let versions: [GameVersion]
    let currentVersionID: String
    let onSelectVersion: (String) -> Void
    let onAddVersion: () -> Void
    let onManageProfiles: () -> Void
    let wantsLauncher: Bool
    let hasLauncher: Bool
    let launcherName: String
    let isLauncherLoading: Bool
    let onOpenLauncher: () -> Void
    let onInstallLauncher: () -> Void
    let wineProcessCount: Int
    let isForceQuittingWine: Bool
    let onForceQuitWine: () -> Void
    @State private var showVersionPicker = false
    @State private var showForceQuitConfirm = false

    var body: some View {
        VStack(spacing: 16) {
            LogoView()

            AppVersionBadge(version: appVersion, build: appBuild)

            HStack(spacing: 8) {
                Button {
                    showForceQuitConfirm = true
                } label: {
                    HStack(spacing: 7) {
                        if isForceQuittingWine {
                            ProgressView()
                                .controlSize(.mini)
                        } else {
                            Circle()
                                .fill(wineProcessCount > 0 ? Color.orange : Color.secondary.opacity(0.45))
                                .frame(width: 7, height: 7)
                        }

                        Text(wineProcessLabel)
                            .font(.caption.weight(.semibold))

                        if wineProcessCount > 0 && !isForceQuittingWine {
                            Image(systemName: "xmark.circle.fill")
                                .font(.caption)
                                .foregroundStyle(Color.red)
                        }
                    }
                    .foregroundStyle(wineProcessCount > 0 ? Color.primary : Color.secondary)
                    .padding(.horizontal, 10)
                    .frame(height: 27)
                    .background(.thinMaterial, in: Capsule())
                    .overlay {
                        Capsule()
                            .strokeBorder(Color.primary.opacity(wineProcessCount > 0 ? 0.16 : 0.08))
                    }
                }
                .buttonStyle(.plain)
                .disabled(wineProcessCount == 0 || isForceQuittingWine)
                .help(wineProcessHelp)
                .alert("Force Quit Wine?", isPresented: $showForceQuitConfirm) {
                    Button("Cancel", role: .cancel) { }
                    Button("Force Quit", role: .destructive) { onForceQuitWine() }
                } message: {
                    Text("This closes every game in the selected Wine bottle. Games in other bottles will keep running.")
                }

                Button {
                    showVersionPicker = true
                } label: {
                    VersionMenuLabel(title: title)
                }
                .buttonStyle(.plain)
                .popover(isPresented: $showVersionPicker, arrowEdge: .bottom) {
                    VersionPickerPopover(
                        versions: versions,
                        currentVersionID: currentVersionID,
                        onSelect: { id in
                            showVersionPicker = false
                            onSelectVersion(id)
                        },
                        onManage: {
                            showVersionPicker = false
                            onManageProfiles()
                        }
                    )
                    .frame(width: 302)
                }

                Button(action: onAddVersion) {
                    Image(systemName: "plus.circle.fill")
                        .font(.system(size: 22))
                        .foregroundStyle(Color.accentColor)
                }
                .buttonStyle(.plain)
                .help("Create a profile from a template")

                if wantsLauncher {
                    if hasLauncher {
                        Button(action: onOpenLauncher) {
                            HStack(spacing: 6) {
                                if isLauncherLoading {
                                    ProgressView()
                                        .controlSize(.mini)
                                }
                                Text(isLauncherLoading ? "Opening…" : launcherName)
                            }
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .disabled(isLauncherLoading)
                    } else {
                        Button("Install Launcher…", action: onInstallLauncher)
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                    }
                }
            }

            Text(subtitle)
                .font(.caption.weight(.medium))
                .foregroundColor(.secondary)
                .frame(maxWidth: .infinity, alignment: .center)
        }
    }

    private var wineProcessLabel: String {
        if isForceQuittingWine {
            return "Stopping Wine…"
        }
        if wineProcessCount == 0 {
            return "Wine idle"
        }
        return "Wine · \(wineProcessCount)"
    }

    private var wineProcessHelp: String {
        if wineProcessCount == 0 {
            return "No Wine processes detected"
        }
        let noun = wineProcessCount == 1 ? "process is" : "processes are"
        return "\(wineProcessCount) Wine-related \(noun) running. Click to stop the selected bottle only."
    }
}

struct MainContentView: View {
    let isMoP: Bool
    let gamePathLabel: String
    let gamePatchLabel: String
    let gameStatus: StatusValue
    let gamePatchStatus: StatusValue
    let onSelectGamePath: () -> Void
    let onOpenGamePath: () -> Void
    let canOpenGamePath: Bool
    let onClearGamePath: () -> Void
    let canClearGamePath: Bool
    let isGamePatched: Bool
    let isGamePatchActionable: Bool
    let isGameOperationInProgress: Bool
    let onPatchGame: () -> Void
    let onUnpatchGame: () -> Void
    let wantsLauncher: Bool
    let launcherPathStatus: StatusValue
    let onSelectLauncherPath: () -> Void
    let onOpenLauncherPath: () -> Void
    let canOpenLauncherPath: Bool
    let onClearLauncherPath: () -> Void
    let canClearLauncherPath: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {

            VStack(alignment: .leading, spacing: 12) {
                if wantsLauncher {
                    PathRow(
                        label: "Launcher Path:",
                        status: launcherPathStatus,
                        buttonTitle: "Set/Change",
                        onOpen: onOpenLauncherPath,
                        canOpen: canOpenLauncherPath,
                        onClear: onClearLauncherPath,
                        canClear: canClearLauncherPath,
                        action: onSelectLauncherPath
                    )
                }
                PathRow(
                    label: gamePathLabel,
                    status: gameStatus,
                    buttonTitle: "Set/Change",
                    onOpen: onOpenGamePath,
                    canOpen: canOpenGamePath,
                    onClear: onClearGamePath,
                    canClear: canClearGamePath,
                    action: onSelectGamePath
                )
            }

            Divider()
                .opacity(0.8)

            VStack(alignment: .leading, spacing: 12) {
                if isMoP {
                    HStack {
                        Text("64-bit Wine")
                        Spacer()
                        StatusLabel(value: gamePatchStatus)
                    }
                    Text("Dedicated MoP bottle · Borderless window · Direct3D 9")
                        .foregroundStyle(.secondary)
                } else {
                    PatchRow(
                        label: gamePatchLabel,
                        status: gamePatchStatus,
                        primaryActionTitle: "Patch",
                        secondaryActionTitle: "Unpatch",
                        primaryDisabled: isGameOperationInProgress || !isGamePatchActionable || isGamePatched,
                        secondaryDisabled: isGameOperationInProgress || !isGamePatchActionable || !isGamePatched,
                        primaryAction: onPatchGame,
                        secondaryAction: onUnpatchGame
                    )
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .background {
            RoundedRectangle(cornerRadius: 16)
                .foregroundStyle(.foreground)
                .opacity(0.04)
        }
    }
}

struct LogoView: View {
    var body: some View {
        Group {
            if let logo = turtleIconImage() {
                Image(nsImage: logo)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 80, height: 80)
            } else {
                Image(systemName: "tortoise.fill")
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 80, height: 80)
                    .foregroundStyle(Color.accentColor)
            }
        }
        .overlay {
            RoundedRectangle(cornerRadius: 16)
                .stroke(.white, lineWidth: 3)
        }
        .compositingGroup()
        .shadow(radius: 12)
    }
}

struct PathRow: View {
    let label: String
    let status: StatusValue
    let buttonTitle: String
    let onOpen: () -> Void
    let canOpen: Bool
    let onClear: () -> Void
    let canClear: Bool
    let action: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Text(label)
                .frame(width: 150, alignment: .leading)

            StatusLabel(value: status)

            Spacer(minLength: 12)

            HStack(spacing: 8) {
                Button(action: onOpen) {
                    Image(systemName: "folder")
                        .frame(width: 16, height: 16)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(!canOpen)
                .help("Open in Finder")
                .accessibilityLabel("Open in Finder")

                Button(role: .destructive, action: onClear) {
                    Image(systemName: "trash")
                        .frame(width: 16, height: 16)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(!canClear)
                .help("Clear selected path (files are not deleted)")
                .accessibilityLabel("Clear selected path")

                Button(buttonTitle, action: action)
                    .buttonStyle(.bordered)
            }
        }
    }
}

struct PatchRow: View {
    let label: String
    let status: StatusValue
    let primaryActionTitle: String
    let secondaryActionTitle: String
    let primaryDisabled: Bool
    let secondaryDisabled: Bool
    let primaryAction: () -> Void
    let secondaryAction: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Text(label)
                .frame(width: 150, alignment: .leading)

            StatusLabel(value: status)

            Spacer(minLength: 12)

            HStack(spacing: 8) {
                Button(primaryActionTitle, action: primaryAction)
                    .buttonStyle(.bordered)
                    .disabled(primaryDisabled)

                Button(secondaryActionTitle, action: secondaryAction)
                    .buttonStyle(.bordered)
                    .disabled(secondaryDisabled)
            }
        }
    }
}

struct BottomBarView: View {
    let isMoP: Bool
    let supportsAddons: Bool
    let supportsMods: Bool
    let onOptions: () -> Void
    let onTroubleshooting: () -> Void
    let onAddons: () -> Void
    let onMods: () -> Void
    let onPlay: () -> Void
    let canPlay: Bool
    let isRunning: Bool
    let isBusy: Bool
    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            HStack(spacing: 12) {
                BottomActionButton(title: "Options", action: onOptions)
                if isMoP {
                    BottomActionButton(title: "MoP Logs", action: {
                        let logs = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/Whitemane-MoP")
                        NSWorkspace.shared.open(logs)
                    })
                } else {
                    BottomActionButton(title: "Troubleshooting", action: onTroubleshooting)
                }
                BottomActionButton(title: "Addons", action: onAddons, disabled: !supportsAddons)
                if !isMoP { BottomActionButton(title: "Mods", action: onMods, disabled: !supportsMods) }
            }

            Spacer(minLength: 20)

            // MoP runs once. Other games can start again after a confirmation.
            Button(isRunning || isBusy ? "Busy" : "Play", action: onPlay)
                .buttonStyle(.play)
                .disabled(!canPlay || isBusy || (isMoP && isRunning))
                .help(isRunning && !isMoP ? "This game is running. Click to start another copy." : "")
        }
    }
}

struct StatusLabel: View {
    let value: StatusValue

    var body: some View {
        Text(value.text)
            .font(.callout)
            .fontWeight(.semibold)
            .foregroundStyle(value.level.color)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct SharedGameIconKey: EnvironmentKey {
    static var defaultValue: NSImage? { nil }
}

extension EnvironmentValues {
    var sharedGameIcon: NSImage? {
        get { self[SharedGameIconKey.self] }
        set { self[SharedGameIconKey.self] = newValue }
    }
}

struct GameIconView: View {
    @Environment(\.sharedGameIcon) private var icon
    var size: CGFloat = 24

    var body: some View {
        Group {
            if let icon {
                Image(nsImage: icon).resizable().scaledToFit()
            } else {
                Image(systemName: "gamecontroller.fill")
                    .resizable().scaledToFit().foregroundStyle(.secondary)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

private struct VersionMenuLabel: View {
    let title: String

    var body: some View {
        HStack(spacing: 10) {
            GameIconView()
                .padding(.leading, 16)
            Text(title)
                .font(.system(size: 24, weight: .semibold))
                .lineLimit(1)
                .truncationMode(.tail)
                .help(title)
                .padding(.trailing, 14)
            Image(systemName: "chevron.down")
                .font(.headline)
                .foregroundStyle(.secondary)
                .padding(.trailing, 16)
        }
        .padding(.vertical, 8)
        .background(Color(nsColor: .controlBackgroundColor).opacity(0.8), in: .capsule)
    }
}

private struct AppVersionBadge: View {
    let version: String
    let build: String?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            Text(version)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color.accentColor)
            if let build {
                Text(build)
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .accessibilityLabel("Build \(build)")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(Color(nsColor: .controlBackgroundColor).opacity(0.8), in: .capsule)
    }
}

private struct BottomActionButton: View {
    let title: String
    let action: () -> Void
    var disabled: Bool = false

    var body: some View {
        Button(title, action: action)
            .font(.system(size: 14, weight: .semibold))
            .padding(.horizontal, 5)
            .padding(.vertical, 6)
            .buttonStyle(.bordered)
            .controlSize(.large)
            .disabled(disabled)
    }
}

private struct AddVersionSheet: View {
    let onAdd: (String, String, Bool) -> Void
    let onCancel: () -> Void

    private let templates = VersionManager.templateOrder.compactMap { VersionManager.profileTemplates[$0] }

    @State private var customName: String = ""
    @State private var selectedBaseID: String = "vanillasilicon"
    @State private var useLauncher: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("Create Profile")
                .font(.title2)
                .fontWeight(.semibold)

            VStack(alignment: .leading, spacing: 8) {
                Text("Profile Name")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                TextField("Name of the profile", text: $customName)
                    .textFieldStyle(.roundedBorder)
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("Template")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Picker("", selection: $selectedBaseID) {
                    ForEach(templates) { option in
                        HStack(spacing: 7) {
                            GameIconView(size: 16)
                            Text(option.displayName)
                        }
                        .tag(option.id)
                    }
                }
                .pickerStyle(.radioGroup)
                if selectedBaseID == VersionManager.genericD3D9TemplateID {
                    Text("For standalone 32-bit Direct3D 9 games. Select the game's .exe after creating the profile.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            if VersionManager.profileTemplates[selectedBaseID]?.usesRosettaPatching == true {
                Divider()

                VStack(alignment: .leading, spacing: 4) {
                    Toggle("Use third-party launcher", isOn: $useLauncher)
                    if useLauncher {
                        Text("You can install the launcher after creating this profile.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            HStack {
                Spacer()
                Button("Cancel", action: onCancel)
                    .keyboardShortcut(.cancelAction)
                Button("Create") {
                    let name = customName.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !name.isEmpty else { return }
                    onAdd(name, selectedBaseID, useLauncher)
                }
                .keyboardShortcut(.defaultAction)
                .disabled(customName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(24)
        .frame(width: 360)
        .animation(.default, value: useLauncher)
        .animation(.default, value: selectedBaseID)
    }
}

private struct VersionPickerPopover: View {
    let versions: [GameVersion]
    let currentVersionID: String
    let onSelect: (String) -> Void
    let onManage: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(Array(versions.enumerated()), id: \.element.id) { index, version in
                        Button {
                            onSelect(version.id)
                        } label: {
                            HStack(spacing: 10) {
                                GameIconView()
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(version.displayName)
                                        .lineLimit(1)
                                        .help(version.displayName)
                                        .font(.system(size: 16, weight: version.id == currentVersionID ? .semibold : .regular))
                                    Text(version.clientDescription)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                if version.id == currentVersionID {
                                    Image(systemName: "checkmark")
                                        .foregroundStyle(Color.accentColor)
                                }
                            }
                            .padding(.vertical, 8)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        if index < versions.count - 1 {
                            Divider()
                        }
                    }
                }
            }
            .frame(height: min(360, CGFloat(versions.count) * 66))
            Divider()
            Button(action: onManage) {
                Label("Manage Profiles…", systemImage: "slider.horizontal.3")
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 12)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 16)
    }
}

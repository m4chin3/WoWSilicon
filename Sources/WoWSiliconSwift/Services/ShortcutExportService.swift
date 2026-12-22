import AppKit
import Foundation

enum ShortcutExportError: LocalizedError {
    case signingFailed(String)
    case outputMissing
    case importFailed

    var errorDescription: String? {
        switch self {
        case .signingFailed(let detail):
            return detail.isEmpty
                ? "macOS could not sign the shortcut. Check your internet connection and try again."
                : "macOS could not sign the shortcut: \(detail)"
        case .outputMissing:
            return "macOS reported that the shortcut was signed, but did not create the file."
        case .importFailed:
            return "The shortcut was created, but could not be opened in Shortcuts."
        }
    }
}

enum ShortcutExportService {
    static func createLaunchShortcut(for version: GameVersion) throws -> URL {
        let bundle = Bundle.main
        guard bundle.bundleURL.pathExtension == "app", let resources = bundle.resourceURL,
              let game = version.gameDirectoryURL else {
            throw SetupError("Open the installed WoWSilicon app and select your game folder first.")
        }
        if version.isMoP {
            try MoPEnvironment(home: FileManager.default.homeDirectoryForCurrentUser,
                               resources: resources, game: game).validate()
        } else {
            // Report launch problems now instead of when the shortcut runs.
            _ = try LaunchService.shared.shortcutShellScript(for: version)
        }
        let id = UUID()
        let signed = try createSignedShortcut(name: "Launch \(version.displayName)",
                                              shellScript: LaunchShortcut.script(app: bundle.bundleURL, id: id))
        try LaunchShortcut(profile: version).save(id: id)
        return signed
    }

    static func createSignedShortcut(name: String, shellScript: String) throws -> URL {
        let fileManager = FileManager.default
        let exportDirectory = fileManager.temporaryDirectory
            .appendingPathComponent("WoWSilicon-Shortcut-\(UUID().uuidString)", isDirectory: true)
        try fileManager.createDirectory(
            at: exportDirectory,
            withIntermediateDirectories: false,
            attributes: [.posixPermissions: 0o700]
        )

        let safeName = sanitizedFilename(name)
        let unsignedURL = exportDirectory.appendingPathComponent("Unsigned.shortcut")
        let signedURL = exportDirectory.appendingPathComponent("\(safeName).shortcut")
        try workflowData(name: name, shellScript: shellScript).write(to: unsignedURL, options: .atomic)
        defer { try? fileManager.removeItem(at: unsignedURL) }

        let result = try ProcessRunner.run(
            executablePath: "/usr/bin/shortcuts",
            arguments: [
                "sign", "--mode", "anyone",
                "--input", unsignedURL.path,
                "--output", signedURL.path
            ],
            timeout: 60
        )
        guard result.exitCode == 0 else {
            throw ShortcutExportError.signingFailed(
                result.combinedOutput.trimmingCharacters(in: .whitespacesAndNewlines)
            )
        }
        guard fileManager.fileExists(atPath: signedURL.path) else {
            throw ShortcutExportError.outputMissing
        }
        return signedURL
    }

    static func openForImport(_ shortcutURL: URL) throws {
        guard NSWorkspace.shared.open(shortcutURL) else {
            throw ShortcutExportError.importFailed
        }
    }

    static func workflowData(name: String, shellScript: String) throws -> Data {
        let workflow: [String: Any] = [
            "WFWorkflowActions": [[
                "WFWorkflowActionIdentifier": "is.workflow.actions.runshellscript",
                "WFWorkflowActionParameters": [
                    // Current macOS parameter names.
                    "WFShellScriptActionInputMethod": "Arguments",
                    "WFShellScriptActionScript": shellScript,
                    "WFShellScriptActionShell": "/bin/zsh",
                    // Retained for older macOS Shortcuts releases.
                    "Input": [
                        "Value": ["Type": "ExtensionInput"],
                        "WFSerializationType": "WFTextTokenAttachment"
                    ],
                    "InputMode": "as arguments",
                    "Script": shellScript,
                    "Shell": "/bin/zsh"
                ]
            ]],
            "WFWorkflowClientRelease": "3.0.2",
            "WFWorkflowClientVersion": "2600.0.0",
            "WFWorkflowIcon": [
                "WFWorkflowIconGlyphNumber": 59511,
                "WFWorkflowIconStartColor": 4282601983
            ],
            "WFWorkflowImportQuestions": [],
            "WFWorkflowInputContentItemClasses": [],
            "WFWorkflowMinimumClientVersion": 900,
            "WFWorkflowMinimumClientVersionString": "900",
            "WFWorkflowName": name,
            "WFWorkflowOutputContentItemClasses": [],
            "WFWorkflowTypes": []
        ]
        return try PropertyListSerialization.data(
            fromPropertyList: workflow,
            format: .binary,
            options: 0
        )
    }

    private static func sanitizedFilename(_ name: String) -> String {
        let invalid = CharacterSet(charactersIn: "/:\\?%*|\"<>")
        let components = name.components(separatedBy: invalid).filter { !$0.isEmpty }
        let sanitized = components.joined(separator: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return sanitized.isEmpty ? "Launch WoW" : sanitized
    }
}

// Signing a workflow must not upload game settings or custom environment values.
// A shortcut can only name a locally exported snapshot, never an arbitrary file.
struct LaunchShortcut: Codable {
    static let argument = "--launch-shortcut"
    // Shortcuts made by earlier builds, which only supported MoP.
    static let mopArgument = "--mop-shortcut"
    let profile: GameVersion

    private struct MoPSnapshot: Decodable {
        let gamePath: String
        let settings: VersionSettings
    }

    static func script(app: URL, id: UUID) -> String {
        let path = LaunchService.shared.shellQuote(app.path)
        return "/usr/bin/open -n -g \(path) --args \(argument) \(id.uuidString)"
    }

    static func id(in arguments: [String]) throws -> UUID? {
        guard let index = arguments.firstIndex(where: { $0 == argument || $0 == mopArgument }) else { return nil }
        guard arguments.indices.contains(index + 1), let id = UUID(uuidString: arguments[index + 1]) else {
            throw SetupError("Invalid launch shortcut. Create the shortcut again in WoWSilicon.")
        }
        return id
    }

    private static func file(id: UUID, support: URL?) throws -> URL {
        guard let base = support ?? FileManager.default.urls(for: .applicationSupportDirectory,
                                                            in: .userDomainMask).first else {
            throw SetupError("Could not find Application Support.")
        }
        return base.appendingPathComponent(MigrationService.currentDirectoryName)
            .appendingPathComponent("Shortcuts")
            .appendingPathComponent(id.uuidString + ".json")
    }

    func save(id: UUID, support: URL? = nil) throws {
        let url = try Self.file(id: id, support: support)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                                withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        try JSONEncoder().encode(self).write(to: url, options: .withoutOverwriting)
    }

    static func profile(id: UUID, support: URL? = nil) throws -> GameVersion {
        let url = try file(id: id, support: support)
        if let info = try? url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey]),
           info.isRegularFile == true, info.isSymbolicLink == false,
           let data = try? Data(contentsOf: url) {
            if let shortcut = try? JSONDecoder().decode(Self.self, from: data) { return shortcut.profile }
            if let snapshot = try? JSONDecoder().decode(MoPSnapshot.self, from: data),
               var profile = VersionManager.profileTemplates["pandasilicon"] {
                profile.gamePath = snapshot.gamePath
                profile.settings = snapshot.settings
                return profile
            }
        }
        throw SetupError("The local shortcut settings are missing or unreadable. Create the shortcut again.")
    }
}

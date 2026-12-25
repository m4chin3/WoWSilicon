import AppKit
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Makes a small app that starts one profile's game through WoWSilicon.
/// It is built and signed on this Mac, so nothing is sent anywhere.
enum LauncherAppService {
    static let identifierPrefix = "local.wowsilicon.launcher."

    static func createLauncher(for version: GameVersion, at destination: URL) throws {
        let bundle = Bundle.main
        guard bundle.bundleURL.pathExtension == "app", let resources = bundle.resourceURL,
              let game = version.gameDirectoryURL else {
            throw SetupError("Open the installed WoWSilicon app and select your game folder first.")
        }
        guard !bundle.bundlePath.contains("/AppTranslocation/") else {
            throw SetupError("Move WoWSilicon to your Applications folder and reopen it first.")
        }
        if version.isMoP {
            try MoPEnvironment(home: FileManager.default.homeDirectoryForCurrentUser,
                               resources: resources, game: game).validate()
        } else {
            // Report launch problems now instead of when the launcher runs.
            _ = try LaunchService.shared.shortcutShellScript(for: version)
        }
        let id = UUID()
        let icon = SharedGameIcon.load(from: [version]).flatMap(NSImage.init(data:))
            ?? NSWorkspace.shared.icon(forFile: bundle.bundlePath)
        try LaunchShortcut(profile: version).save(id: id)
        do {
            try build(app: bundle.bundleURL, id: id, icon: icon, at: destination)
        } catch {
            LaunchShortcut.remove(id: id)
            throw error
        }
    }

    static func build(app: URL, id: UUID, icon: NSImage?, at destination: URL) throws {
        let fm = FileManager.default
        let replacing = fm.fileExists(atPath: destination.path)
        guard !replacing || isLauncher(destination) else {
            throw SetupError("\(destination.lastPathComponent) is a different app. Choose another name or folder.")
        }
        // Finish the app in a temporary folder on the same disk, then move it into place.
        let work = try fm.url(for: .itemReplacementDirectory, in: .userDomainMask,
                              appropriateFor: destination, create: true)
        defer { try? fm.removeItem(at: work) }
        let bundle = work.appendingPathComponent(destination.lastPathComponent)
        let contents = bundle.appendingPathComponent("Contents")
        for folder in ["MacOS", "Resources"] {
            try fm.createDirectory(at: contents.appendingPathComponent(folder), withIntermediateDirectories: true)
        }
        let name = destination.deletingPathExtension().lastPathComponent
        var info: [String: Any] = [
            "CFBundleExecutable": "launch",
            "CFBundleIdentifier": identifierPrefix + id.uuidString,
            "CFBundleInfoDictionaryVersion": "6.0",
            "CFBundleName": name,
            "CFBundleDisplayName": name,
            "CFBundlePackageType": "APPL",
            "CFBundleShortVersionString": "1.0",
            "CFBundleVersion": "1",
            "LSApplicationCategoryType": "public.app-category.games",
            "LSUIElement": true
        ]
        if let icon, let data = icns(from: icon) {
            try data.write(to: contents.appendingPathComponent("Resources/icon.icns"))
            info["CFBundleIconFile"] = "icon"
        }
        try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
            .write(to: contents.appendingPathComponent("Info.plist"))
        let executable = contents.appendingPathComponent("MacOS/launch")
        try Data(LaunchShortcut.script(app: app, id: id).utf8).write(to: executable)
        try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: executable.path)
        let signing = try ProcessRunner.run(executablePath: "/usr/bin/codesign",
                                            arguments: ["--sign", "-", "--force", bundle.path], timeout: 20)
        guard signing.exitCode == 0 else {
            throw SetupError("Could not sign the launcher app. \(signing.combinedOutput)")
        }
        if replacing {
            _ = try fm.replaceItemAt(destination, withItemAt: bundle)
        } else {
            try fm.moveItem(at: bundle, to: destination)
        }
    }

    static func isLauncher(_ app: URL) -> Bool {
        guard let data = try? Data(contentsOf: app.appendingPathComponent("Contents/Info.plist")),
              let info = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        else { return false }
        return (info["CFBundleIdentifier"] as? String)?.hasPrefix(identifierPrefix) == true
    }

    static func suggestedName(for version: GameVersion) -> String {
        let name = version.displayName.components(separatedBy: CharacterSet(charactersIn: "/:")).joined(separator: "-")
            .trimmingCharacters(in: CharacterSet(charactersIn: ".").union(.whitespacesAndNewlines))
        return (name.isEmpty ? "WoW" : name) + ".app"
    }

    private static func icns(from image: NSImage) -> Data? {
        let data = NSMutableData()
        let sizes = [16, 32, 128, 256, 512]
        guard let output = CGImageDestinationCreateWithData(data, UTType.icns.identifier as CFString, sizes.count, nil)
        else { return nil }
        for size in sizes {
            guard let context = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                                          space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
            var rect = CGRect(x: 0, y: 0, width: size, height: size)
            guard let source = image.cgImage(forProposedRect: &rect, context: nil, hints: nil) else { return nil }
            context.interpolationQuality = .high
            context.draw(source, in: CGRect(x: 0, y: 0, width: size, height: size))
            guard let scaled = context.makeImage() else { return nil }
            CGImageDestinationAddImage(output, scaled, nil)
        }
        return CGImageDestinationFinalize(output) ? data as Data : nil
    }
}

// A launcher holds no game settings itself. It can only name a locally saved
// file, which names the profile and keeps a copy in case that is removed.
// Shortcuts from earlier builds do the same.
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
        return """
        #!/bin/sh
        /usr/bin/open -n -g \(path) --args \(argument) \(id.uuidString) && exit
        /usr/bin/osascript -e 'display alert "WoWSilicon could not be opened" message "If you moved it, open it and create this launcher again."'

        """
    }

    static func id(in arguments: [String]) throws -> UUID? {
        guard let index = arguments.firstIndex(where: { $0 == argument || $0 == mopArgument }) else { return nil }
        guard arguments.indices.contains(index + 1), let id = UUID(uuidString: arguments[index + 1]) else {
            throw SetupError("This launcher is invalid. Create it again in WoWSilicon.")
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

    static func remove(id: UUID, support: URL? = nil) {
        if let url = try? file(id: id, support: support) { try? FileManager.default.removeItem(at: url) }
    }

    static func profile(id: UUID, support: URL? = nil) throws -> GameVersion {
        let url = try file(id: id, support: support)
        if let info = try? url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey]),
           info.isRegularFile == true, info.isSymbolicLink == false,
           let data = try? Data(contentsOf: url) {
            if let saved = try? JSONDecoder().decode(Self.self, from: data).profile {
                return VersionStore(supportDirectory: support).savedProfile(id: saved.id) ?? saved
            }
            if let snapshot = try? JSONDecoder().decode(MoPSnapshot.self, from: data),
               var profile = VersionManager.profileTemplates["pandasilicon"] {
                profile.gamePath = snapshot.gamePath
                profile.settings = snapshot.settings
                return profile
            }
        }
        throw SetupError("The settings saved for this launcher are missing or unreadable. Create it again in WoWSilicon.")
    }
}

import Foundation

enum SiliconPatchSelection {
    static let loader = "mods/winerosetta.dll"
    static let stock = "mods/libSiliconPatch.dll"
    static let skinLevels = "libSiliconPatch_Whitemane_SkinLevels.dll"
    static let preview = "libSiliconPatch_WOTLK_3.3.0_preview.dll"

    static func normalized(_ line: String) -> String {
        line.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "\\", with: "/").lowercased()
    }

    static func isPatch(_ line: String) -> Bool {
        let path = normalized(line)
        let name = path.hasPrefix("mods/") ? String(path.dropFirst(5)) : path
        return !name.contains("/") && name.hasPrefix("libsiliconpatch") && name.hasSuffix(".dll")
    }

    // dlls.txt is authoritative while a Wrath client is patched: a list with no
    // patch is then a deliberate opt-out. Unpatching removes the loader.
    static func isManaged(_ version: GameVersion) -> Bool {
        guard version.wowVersion == "3.3.5a", let game = version.gameDirectoryURL else { return false }
        return FileManager.default.fileExists(atPath: game.appendingPathComponent("dlls.txt").path)
            && FileManager.default.fileExists(atPath: game.appendingPathComponent(loader).path)
    }

    static func selected(for version: GameVersion) -> String? {
        guard version.libSiliconPatchSubdirectory != nil else { return nil }
        if version.wowVersion == "3.3.5a", let game = version.gameDirectoryURL {
            let url = game.appendingPathComponent("dlls.txt")
            if FileManager.default.fileExists(atPath: url.path) {
                guard let text = try? String(contentsOf: url, encoding: .utf8) else { return nil }
                if let line = text.components(separatedBy: .newlines).first(where: isPatch) {
                    let path = line.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "\\", with: "/")
                    return "mods/" + (path as NSString).lastPathComponent
                }
                if isManaged(version) { return nil }
            }
        }
        return version.settings.enableLibSiliconPatch ? stock : nil
    }

    static func usesStock(_ version: GameVersion) -> Bool {
        selected(for: version)?.lowercased() == stock.lowercased()
    }

    static func ordered(_ lines: [String], selecting patch: String?) -> [String] {
        let rest = lines.filter {
            let key = normalized($0)
            return !key.isEmpty && key != loader && key != "winerosetta.dll" && !isPatch($0)
        }
        return [loader] + [patch].compactMap { $0 } + rest
    }

    static func isRebuffedWrath(_ version: GameVersion) -> Bool {
        guard version.isWorldOfWarcraft, version.wowVersion == "3.3.5a", version.supportsDLLLoading,
              !version.pointsToMoP, let game = version.gameDirectoryURL else { return false }
        return FileManager.default.isReadableFile(atPath: game.appendingPathComponent("rebuffed.dll").path)
    }

    static func compatibilitySelected(_ version: GameVersion) -> Bool {
        isRebuffedWrath(version) && selected(for: version)?.lowercased() == "mods/" + skinLevels.lowercased()
    }

    static func setCompatibility(_ enabled: Bool, for version: GameVersion) throws {
        guard isRebuffedWrath(version), let game = version.gameDirectoryURL,
              let subdirectory = version.libSiliconPatchSubdirectory else {
            throw PatchServiceError.gameClientNotDetected
        }
        let fm = FileManager.default
        let list = game.appendingPathComponent("dlls.txt")
        let dll = game.appendingPathComponent("mods/" + skinLevels)
        for path in [game.appendingPathComponent("mods"), list, dll] {
            guard (try? fm.destinationOfSymbolicLink(atPath: path.path)) == nil else {
                throw SetupError("Cannot change a linked mod folder or file.")
            }
        }
        guard fm.isReadableFile(atPath: game.appendingPathComponent(loader).path),
              fm.isReadableFile(atPath: list.path) else {
            throw SetupError("Apply the Wrath game patch first, then enable compatibility.")
        }
        let before = try String(contentsOf: list, encoding: .utf8)
        let lines = before.components(separatedBy: .newlines)
        if enabled {
            try stageWrathFixes(for: version, in: game)
            guard let reference = PatchService.resourceURL(named: (skinLevels as NSString).deletingPathExtension,
                                                          extension: "dll", subdirectory: subdirectory),
                  fm.contentsEqual(atPath: reference.path, andPath: dll.path) else {
                throw SetupError("The installed SkinLevels DLL differs from the bundled version. Review it in Mods before enabling compatibility.")
            }
        } else if !compatibilitySelected(version) {
            return
        }
        let output = ordered(lines, selecting: enabled ? "mods/" + skinLevels : nil)
        let eol = before.contains("\r\n") ? "\r\n" : "\n"
        let after = output.joined(separator: eol) + eol
        guard try String(contentsOf: list, encoding: .utf8) == before else {
            throw SetupError("The mod list changed. Reopen Options and try again.")
        }
        if after != before { try after.write(to: list, atomically: true, encoding: .utf8) }
    }

    static func stageWrathFixes(for version: GameVersion, in game: URL) throws {
        guard version.wowVersion == "3.3.5a", !version.pointsToMoP,
              let subdirectory = version.libSiliconPatchSubdirectory else { return }
        // Make the fix available in Mod Manager. Existing files and the active choice take priority.
        guard FileManager.default.fileExists(atPath: game.appendingPathComponent("rebuffed.dll").path) else { return }
        let destination = game.appendingPathComponent("mods").appendingPathComponent(skinLevels)
        guard !FileManager.default.fileExists(atPath: destination.path) else { return }
        guard let source = PatchService.resourceURL(named: (skinLevels as NSString).deletingPathExtension,
                                                    extension: "dll", subdirectory: subdirectory) else {
            throw PatchServiceError.resourceMissing(skinLevels)
        }
        try FileManager.default.copyItem(at: source, to: destination)
    }
}

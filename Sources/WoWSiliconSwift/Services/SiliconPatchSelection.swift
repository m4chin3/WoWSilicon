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

    // dlls.txt is authoritative for Wrath. An existing list with no patch is a deliberate opt-out.
    static func selected(for version: GameVersion) -> String? {
        guard version.libSiliconPatchSubdirectory != nil else { return nil }
        if version.wowVersion == "3.3.5a", let game = version.gameDirectoryURL {
            let url = game.appendingPathComponent("dlls.txt")
            if FileManager.default.fileExists(atPath: url.path) {
                guard let text = try? String(contentsOf: url, encoding: .utf8) else { return nil }
                let entries = text.components(separatedBy: .newlines).filter(isPatch)
                return entries.first.map { line in
                    let path = line.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "\\", with: "/")
                    return "mods/" + (path as NSString).lastPathComponent
                }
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

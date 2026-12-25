import Foundation

struct VersionStore {
    struct LoadResult {
        var manager: VersionManager
        var warnings: [String]
        var decodeFailed: Bool = false
        var unreadableBackup: URL?
        var requiresLegacyPrefsMigration: Bool = false
    }

    private let fileManager: FileManager
    private let supportDirectory: URL?
    private let directoryName = MigrationService.currentDirectoryName
    private let fileName = "versions.json"

    init(fileManager: FileManager = .default, supportDirectory: URL? = nil) {
        self.fileManager = fileManager
        self.supportDirectory = supportDirectory
    }

    func loadVersionManager() -> LoadResult {
        var warnings: [String] = []

        guard let versionsURL = versionsFileURL() else {
            warnings.append("Failed to resolve Application Support directory. Using defaults.")
            return LoadResult(
                manager: .makeDefault(),
                warnings: warnings,
                requiresLegacyPrefsMigration: true
            )
        }

        var manager: VersionManager
        var loadedFromNewStore = false
        var decodeFailed = false
        var unreadableBackup: URL?
        if fileManager.fileExists(atPath: versionsURL.path) {
            do {
                let data = try Data(contentsOf: versionsURL)
                manager = try JSONDecoder().decode(VersionManager.self, from: data)
                loadedFromNewStore = true
            } catch {
                warnings.append("Failed to load versions.json: \(error.localizedDescription)")
                manager = VersionManager.makeDefault()
                decodeFailed = true
                unreadableBackup = backUpUnreadableProfiles(versionsURL)
            }
        } else {
            manager = VersionManager.makeDefault()
        }

        let legacyStore = manager.profileSchemaVersion == nil
        let needsLegacyMerge = !loadedFromNewStore || (legacyStore && manager.versions.values.allSatisfy {
            $0.gamePath.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        })
        var mergedFromLegacy = false
        if !decodeFailed, needsLegacyMerge, let legacy = loadLegacyVersionManager() {
            manager = merge(current: manager, legacy: legacy)
            manager.profileSchemaVersion = nil
            mergedFromLegacy = true
        }

        manager.normalizeProfileList()

        if legacyStore || mergedFromLegacy {
            do {
                try save(manager: manager)
            } catch {
                warnings.append("Failed to save migrated profiles: \(error.localizedDescription)")
            }
        }

        return LoadResult(
            manager: manager,
            warnings: warnings,
            decodeFailed: decodeFailed,
            unreadableBackup: unreadableBackup,
            requiresLegacyPrefsMigration: !loadedFromNewStore
        )
    }

    /// One saved profile as it is now. Only reads, unlike `loadVersionManager`.
    func savedProfile(id: String) -> GameVersion? {
        guard let url = versionsFileURL(), let data = try? Data(contentsOf: url) else { return nil }
        return (try? JSONDecoder().decode(VersionManager.self, from: data))?.versions[id]
    }

    // Saving a new list replaces the file, so keep a copy. Returns nil if that failed.
    private func backUpUnreadableProfiles(_ file: URL) -> URL? {
        let folder = file.deletingLastPathComponent().appendingPathComponent("Backups", isDirectory: true)
        let prefix = "unreadable-profiles-"
        let earlier = (try? fileManager.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        if let copy = earlier.first(where: {
            $0.lastPathComponent.hasPrefix(prefix) && fileManager.contentsEqual(atPath: $0.path, andPath: file.path)
        }) { return copy }
        let copy = folder.appendingPathComponent(prefix + UUID().uuidString + ".json")
        do {
            try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
            try fileManager.copyItem(at: file, to: copy)
            return copy
        } catch {
            return nil
        }
    }

    func save(manager: VersionManager) throws {
        guard let fileURL = versionsFileURL() else {
            throw VersionStoreError.unableToLocateSupportDirectory
        }

        let directoryURL = fileURL.deletingLastPathComponent()
        if !fileManager.fileExists(atPath: directoryURL.path) {
            try fileManager.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        }

        var managerToSave = manager
        managerToSave.normalizeProfileList()

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(managerToSave)
        if (try? Data(contentsOf: fileURL)) == data {
            return
        }
        try data.write(to: fileURL, options: .atomic)
    }

    private func versionsFileURL() -> URL? {
        guard let supportDirectory = supportDirectory ?? fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return nil
        }
        return supportDirectory
            .appendingPathComponent(directoryName, isDirectory: true)
            .appendingPathComponent(fileName, isDirectory: false)
    }

    private func legacyVersionsFileURL() -> URL? {
        guard let supportDirectory = supportDirectory ?? fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return nil
        }
        return supportDirectory
            .appendingPathComponent(directoryName, isDirectory: true)
            .appendingPathComponent("version_manager.json", isDirectory: false)
    }

    private func loadLegacyVersionManager() -> VersionManager? {
        guard let legacyURL = legacyVersionsFileURL(),
              fileManager.fileExists(atPath: legacyURL.path) else {
            return nil
        }

        do {
            let data = try Data(contentsOf: legacyURL)
            guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                return nil
            }

            var legacyManager = VersionManager.makeDefault()

            if let currentID = root["current_version_id"] as? String,
               VersionManager.defaultVersions[currentID] != nil {
                legacyManager.currentVersionID = currentID
            }

            guard let legacyVersions = root["versions"] as? [String: Any] else {
                return legacyManager
            }

            for (id, payload) in legacyVersions {
                guard var version = VersionManager.defaultVersions[id],
                      let dict = payload as? [String: Any] else {
                    continue
                }

                if let rawGamePath = dict["game_path"] as? String {
                    let trimmed = rawGamePath.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmed.isEmpty {
                        version.gamePath = trimmed
                    }
                }

                if let settings = dict["settings"] as? [String: Any] {
                    if let value = settings["environment_variables"] as? String {
                        version.settings.environmentVariables = value
                    }
                    if let value = settings["vanilla_tweaks_parameters"] as? String {
                        version.settings.vanillaTweaksParameters = value
                    }
                    if let value = settings["enable_vanilla_tweaks"] as? Bool {
                        version.settings.enableVanillaTweaks = value
                    }
                    if let value = settings["remap_option_as_alt"] as? Bool {
                        version.settings.remapOptionAsAlt = value
                    }
                    if let value = settings["auto_delete_wdb"] as? Bool {
                        version.settings.autoDeleteWdb = value
                    }
                    if let value = settings["enable_metal_hud"] as? Bool {
                        version.settings.enableMetalHud = value
                    }
                    if let value = settings["show_terminal_normally"] as? Bool {
                        version.settings.showTerminalNormally = value
                    }
                    if let value = settings["enable_lib_silicon_patch"] as? Bool {
                        version.settings.enableLibSiliconPatch = value
                    }
                    if let value = settings["user_disabled_lib_silicon_patch"] as? Bool {
                        version.settings.userDisabledLibSiliconPatch = value
                    }
                    // Legacy graphics bool migration
                    var gs = version.settings.graphicsSettings
                    if let value = settings["reduce_terrain_distance"] as? Bool, value {
                        gs.viewDistance = 177
                    }
                    if let value = settings["set_multisample_to_2x"] as? Bool, value {
                        gs.multisampling = .x2
                    }
                    if let value = settings["set_shadow_lod_0"] as? Bool, value {
                        gs.shadowQuality = .off
                    }
                    version.settings.graphicsSettings = gs
                }

                legacyManager.versions[id] = version
            }

            return legacyManager
        } catch {
            debugPrint("Failed to parse legacy version_manager.json: \(error.localizedDescription)")
            return nil
        }
    }

    private func merge(current: VersionManager, legacy: VersionManager) -> VersionManager {
        var merged = current

        for (id, legacyVersion) in legacy.versions {
            guard var target = merged.versions[id] else {
                merged.versions[id] = legacyVersion
                continue
            }

            if target.gamePath.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
               !legacyVersion.gamePath.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                target.gamePath = legacyVersion.gamePath
            }

            // Merge settings (legacy values take precedence if set)
            target.settings = mergeSettings(current: target.settings, legacy: legacyVersion.settings)

            merged.versions[id] = target
        }

        if let legacyCurrent = legacy.versions[legacy.currentVersionID] {
            let legacyHasPaths = !legacyCurrent.gamePath.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            if legacyHasPaths {
                merged.currentVersionID = legacy.currentVersionID
            }
        }

        return merged
    }

    private func mergeSettings(current: VersionSettings, legacy: VersionSettings) -> VersionSettings {
        var merged = current

        if !legacy.environmentVariables.isEmpty {
            merged.environmentVariables = legacy.environmentVariables
        }
        let trimmedLegacyParameters = legacy.vanillaTweaksParameters.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedLegacyParameters.isEmpty {
            merged.vanillaTweaksParameters = trimmedLegacyParameters
        }
        merged.enableVanillaTweaks = legacy.enableVanillaTweaks
        merged.autoDeleteWdb = legacy.autoDeleteWdb
        merged.enableMetalHud = legacy.enableMetalHud
        merged.showTerminalNormally = legacy.showTerminalNormally
        merged.remapOptionAsAlt = legacy.remapOptionAsAlt
        merged.graphicsSettings = legacy.graphicsSettings
        merged.enableLibSiliconPatch = legacy.enableLibSiliconPatch
        merged.userDisabledLibSiliconPatch = legacy.userDisabledLibSiliconPatch

        return merged
    }
}

enum VersionStoreError: Error {
    case unableToLocateSupportDirectory
}

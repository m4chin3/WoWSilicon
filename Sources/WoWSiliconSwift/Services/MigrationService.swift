import Foundation

enum MigrationService {
    static let legacyDirectoryName = "TurtleSilicon"
    static let currentDirectoryName = "WoWSilicon"
    static let forkDirectoryName = "WoWSilicon-MoP"
    private static let settingsFiles = ["versions.json", "prefs.json", "normalize-audio", "spatial-audio-mode"]

    // Run before any store reads. Settings from early fork builds win over the
    // original app's. Each step can be repeated, so an interrupted move resumes.
    static func prepareSettings(support: URL? = nil) throws {
        guard let base = support ?? applicationSupportURL() else {
            throw MigrationError.unableToLocateSupportDirectory
        }
        let fm = FileManager.default
        let fork = base.appendingPathComponent(forkDirectoryName, isDirectory: true)
        let current = base.appendingPathComponent(currentDirectoryName, isDirectory: true)
        let hasForkSettings = fm.fileExists(atPath: fork.path)
        if hasForkSettings || hasOriginalProfiles(in: current) {
            try backUpSettings(in: current)
        }
        guard hasForkSettings else { return }
        try fm.createDirectory(at: current, withIntermediateDirectories: true)
        for item in try fm.contentsOfDirectory(at: fork, includingPropertiesForKeys: nil) {
            try move(item, into: current)
        }
        if try fm.contentsOfDirectory(atPath: fork.path).isEmpty {
            try fm.removeItem(at: fork)
        }
    }

    // The original app writes no profile schema version. Loading its list
    // removes unused templates, so keep a copy first.
    private static func hasOriginalProfiles(in directory: URL) -> Bool {
        guard let data = try? Data(contentsOf: directory.appendingPathComponent("versions.json")),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return false }
        return root["profileSchemaVersion"] == nil
    }

    private static func backUpSettings(in directory: URL) throws {
        let fm = FileManager.default
        let files = settingsFiles.map(directory.appendingPathComponent).filter { fm.fileExists(atPath: $0.path) }
        guard !files.isEmpty else { return }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let name = "original-settings-\(formatter.string(from: Date()))"
        let backup = available(name, in: directory.appendingPathComponent("Backups", isDirectory: true))
        try fm.createDirectory(at: backup, withIntermediateDirectories: true)
        for file in files {
            try fm.copyItem(at: file, to: backup.appendingPathComponent(file.lastPathComponent))
        }
    }

    private static func move(_ item: URL, into directory: URL) throws {
        let fm = FileManager.default
        let target = directory.appendingPathComponent(item.lastPathComponent)
        var targetIsDirectory: ObjCBool = false
        guard fm.fileExists(atPath: target.path, isDirectory: &targetIsDirectory) else {
            try fm.moveItem(at: item, to: target)
            return
        }
        var itemIsDirectory: ObjCBool = false
        _ = fm.fileExists(atPath: item.path, isDirectory: &itemIsDirectory)
        if itemIsDirectory.boolValue, targetIsDirectory.boolValue {
            for child in try fm.contentsOfDirectory(at: item, includingPropertiesForKeys: nil) {
                try fm.moveItem(at: child, to: available(child.lastPathComponent, in: target))
            }
            try fm.removeItem(at: item)
        } else if !itemIsDirectory.boolValue, !targetIsDirectory.boolValue {
            _ = try fm.replaceItemAt(target, withItemAt: item)
        } else {
            try fm.moveItem(at: item, to: available(item.lastPathComponent, in: directory))
        }
    }

    private static func available(_ name: String, in directory: URL) -> URL {
        let url = directory.appendingPathComponent(name)
        guard FileManager.default.fileExists(atPath: url.path) else { return url }
        return directory.appendingPathComponent("\(name)-\(UUID().uuidString)")
    }

    // Migrating never replaces files, so it only helps before profiles exist here.
    static func shouldOfferLegacyMigration(support: URL? = nil) -> Bool {
        guard let support = support ?? applicationSupportURL() else { return false }
        let fm = FileManager.default
        return fm.fileExists(atPath: support.appendingPathComponent(legacyDirectoryName).path)
            && !fm.fileExists(atPath: support.appendingPathComponent(currentDirectoryName + "/versions.json").path)
    }

    static func migrate(support: URL? = nil) throws {
        guard let support = support ?? applicationSupportURL() else {
            throw MigrationError.unableToLocateSupportDirectory
        }
        let fm = FileManager.default
        let legacy = support.appendingPathComponent(legacyDirectoryName, isDirectory: true)
        let current = support.appendingPathComponent(currentDirectoryName, isDirectory: true)

        guard fm.fileExists(atPath: legacy.path) else { return }

        if fm.fileExists(atPath: current.path) {
            let contents = try fm.contentsOfDirectory(at: legacy, includingPropertiesForKeys: nil)
            for item in contents {
                let dest = current.appendingPathComponent(item.lastPathComponent)
                if !fm.fileExists(atPath: dest.path) {
                    try fm.moveItem(at: item, to: dest)
                }
            }
            // Keep anything that was not moved.
            if try fm.contentsOfDirectory(atPath: legacy.path).isEmpty { try fm.removeItem(at: legacy) }
        } else {
            try fm.moveItem(at: legacy, to: current)
        }
    }

    private static func applicationSupportURL() -> URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
    }
}

enum MigrationError: Error {
    case unableToLocateSupportDirectory
}

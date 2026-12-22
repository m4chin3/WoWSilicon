import Foundation

enum MigrationService {
    static let legacyDirectoryName = "TurtleSilicon"
    static let currentDirectoryName = "WoWSilicon-MoP"

    // Copy preferences once. Never move, merge into, or rewrite the stable app's data.
    static func importStableSettings(support: URL? = nil) throws {
        guard let base = support ?? applicationSupportURL() else {
            throw MigrationError.unableToLocateSupportDirectory
        }
        let fm = FileManager.default
        let source = base.appendingPathComponent("WoWSilicon")
        let dest = base.appendingPathComponent(currentDirectoryName)
        for name in ["versions.json", "prefs.json"] {
            let input = source.appendingPathComponent(name)
            let output = dest.appendingPathComponent(name)
            guard fm.fileExists(atPath: input.path), !fm.fileExists(atPath: output.path) else { continue }
            let bytes = try Data(contentsOf: input)
            try fm.createDirectory(at: dest, withIntermediateDirectories: true)
            try bytes.write(to: output, options: .withoutOverwriting)
        }
    }

    static func legacyDirectoryExists() -> Bool {
        guard let support = applicationSupportURL() else { return false }
        let legacy = support.appendingPathComponent(legacyDirectoryName, isDirectory: true)
        return FileManager.default.fileExists(atPath: legacy.path)
    }

    static func migrate() throws {
        guard let support = applicationSupportURL() else {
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
            try fm.removeItem(at: legacy)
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

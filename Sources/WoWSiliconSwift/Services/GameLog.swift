import Foundation

/// The Wine output of one game session. Each launch gets its own file and only
/// the latest few are kept.
enum GameLog {
    static let limit = 10

    static var folder: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/WoWSilicon")
    }

    static func newFile(in folder: URL = folder) -> URL {
        folder.appendingPathComponent("wine-\(UUID().uuidString).log")
    }

    /// Creates the log and removes the oldest ones beyond the limit.
    static func create(at url: URL, profileName: String) throws -> FileHandle {
        let fm = FileManager.default
        let folder = url.deletingLastPathComponent()
        try fm.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        prune(folder, keeping: limit - 1)
        let header = "\(profileName), \(Date().formatted(.iso8601)), WoWSilicon \(appVersion) \(appBuild ?? "")\n"
        guard fm.createFile(atPath: url.path, contents: Data(header.utf8), attributes: [.posixPermissions: 0o600]) else {
            throw SetupError("Unable to create the Wine log.")
        }
        let file = try FileHandle(forWritingTo: url)
        try file.seekToEnd()
        return file
    }

    /// Only touches files named like the ones made here, since other tools and
    /// config backups can share the folder.
    static func prune(_ folder: URL, keeping count: Int) {
        let keys: Set<URLResourceKey> = [.contentModificationDateKey, .isRegularFileKey]
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: Array(keys))) ?? []
        let logs = files.compactMap { url -> (url: URL, date: Date)? in
            let name = url.lastPathComponent
            guard name.hasPrefix("wine-"), name.hasSuffix(".log"),
                  UUID(uuidString: String(name.dropFirst(5).dropLast(4))) != nil,
                  let values = try? url.resourceValues(forKeys: keys), values.isRegularFile == true,
                  let date = values.contentModificationDate else { return nil }
            return (url, date)
        }
        for log in logs.sorted(by: { $0.date > $1.date }).dropFirst(count) {
            try? FileManager.default.removeItem(at: log.url)
        }
    }

    /// The last line that says the game crashed, if there is one near the end.
    static func crashReason(at url: URL) -> String? {
        guard let file = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? file.close() }
        guard let size = try? file.seekToEnd(), (try? file.seek(toOffset: size - min(size, 65_536))) != nil,
              let data = try? file.readToEnd() else { return nil }
        return crashReason(in: String(decoding: data, as: UTF8.self))
    }

    static func crashReason(in text: String) -> String? {
        let signs = ["wine: Unhandled ", "rosetta error: ", "assertion failed ["]
        for line in text.split(whereSeparator: \.isNewline).reversed() {
            for sign in signs {
                if let match = line.range(of: sign) { return String(line[match.lowerBound...].prefix(200)) }
            }
        }
        return nil
    }
}

/// A game that WoWSilicon started and that has now closed.
struct GameExit: Sendable {
    let version: GameVersion
    let started: Date
    let log: URL
}

import Foundation

/// A log that WoW writes to its Errors folder when it stops on a fatal error.
struct GameErrorLog: Equatable, Sendable {
    let url: URL
    let reason: String?

    static func latest(in game: URL, since start: Date) -> GameErrorLog? {
        let keys: Set<URLResourceKey> = [.contentModificationDateKey, .isRegularFileKey]
        let files = (try? FileManager.default.contentsOfDirectory(
            at: game.appendingPathComponent("Errors", isDirectory: true), includingPropertiesForKeys: Array(keys)
        )) ?? []
        let logs = files.compactMap { url -> (url: URL, date: Date)? in
            guard url.pathExtension.lowercased() == "txt",
                  let values = try? url.resourceValues(forKeys: keys), values.isRegularFile == true,
                  let date = values.contentModificationDate, date >= start else { return nil }
            return (url, date)
        }
        guard let url = logs.max(by: { $0.date < $1.date })?.url else { return nil }
        return GameErrorLog(url: url, reason: reason(at: url))
    }

    private static func reason(at url: URL) -> String? {
        guard let file = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? file.close() }
        guard let data = try? file.read(upToCount: 16_384) else { return nil }
        return reason(in: String(decoding: data, as: UTF8.self))
    }

    /// The first line after "This application has encountered a critical error:".
    static func reason(in text: String) -> String? {
        let lines = text.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }
        guard let heading = lines.firstIndex(where: { $0.lowercased().hasSuffix("encountered a critical error:") }) else { return nil }
        return lines[(heading + 1)...].first { !$0.isEmpty }.map { String($0.prefix(200)) }
    }
}

struct GameCrashNotice: Equatable {
    let profileName: String
    let log: GameErrorLog
    /// The game saved no error log of its own, so `log` is Wine's output.
    var isWineLog = false

    var title: String { "\(profileName) Crashed" }
    var message: String {
        let source = isWineLog ? "The Wine log says" : "The game reported"
        let reason = log.reason.map { "\(source): \($0)\n\n" } ?? ""
        return reason + (isWineLog ? "The game did not save an error log of its own."
            : "It saved an error log in the game’s Errors folder.")
    }
}

/// Decides when to look for an error log. Sessions are kept by game folder,
/// since several profiles can share one.
struct GameCrashWatch {
    struct Session: Equatable, Sendable {
        let profileName: String
        let folder: URL
        let started: Date
        var lastRunning: Date?
    }

    private var sessions: [String: Session] = [:]
    private(set) var isWaitingForLog = false

    mutating func start(_ version: GameVersion, at date: Date) {
        guard version.isWorldOfWarcraft, let folder = version.gameDirectoryURL else { return }
        sessions[folder.path] = Session(profileName: version.displayName, folder: folder, started: date)
    }

    mutating func stop(folder: URL) { sessions[folder.path] = nil }

    /// Returns the sessions whose game is not running, to check for a new log.
    /// Games started outside this window are picked up when they are first seen.
    mutating func update(running: [GameVersion], at now: Date) -> [Session] {
        for version in running {
            guard let path = version.gameDirectoryURL?.path else { continue }
            if sessions[path] == nil { start(version, at: now) }
            sessions[path]?.lastRunning = now
        }
        let ended = sessions.values.filter { $0.lastRunning != now }
        // The game can take a moment to appear in the process list or to save its log.
        sessions = sessions.filter { now < ($0.value.lastRunning?.addingTimeInterval(10) ?? $0.value.started.addingTimeInterval(30)) }
        isWaitingForLog = sessions.values.contains { $0.lastRunning != now }
        return ended
    }
}

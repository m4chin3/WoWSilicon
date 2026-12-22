import Darwin
import Foundation

enum WineProcessMonitor {
    private static let wineHostExecutables: Set<String> = [
        "wine",
        "wine64",
        "wine-preloader",
        "wine64-preloader",
        "wineserver",
        "wineloader",
        "wineloader2"
    ]

    private static let wineWindowsExecutables: Set<String> = [
        "explorer.exe",
        "plugplay.exe",
        "rpcss.exe",
        "services.exe",
        "start.exe",
        "svchost.exe",
        "winedevice.exe",
        "wineboot.exe"
    ]

    static func currentApplicationProcessCount() -> Int? {
        currentApplicationProcessIDs()?.count
    }

    /// The command of every running Windows program, without Wine's own helpers.
    static func currentApplicationCommands() -> [String]? {
        guard let processList = processList() else { return nil }
        let root = BundledWineRuntime.rootURL()?.path
        return Array(applicationProcesses(in: processList, runtimeRoot: root) { isRunningBundledWine($0, root: root) }.values)
    }

    /// Whether one of these commands is the profile's own game. Wine lists games
    /// by their Windows path (Z:\Games\WoW.exe) or their Mac path.
    static func isGameRunning(_ version: GameVersion, in commands: [String], bottle: URL) -> Bool {
        guard let game = version.gameDirectoryURL else { return false }
        var names = ["wow.exe", "wow_tweaked.exe", "ascension.exe"]
        if version.isMoP { names = [MoPEnvironment.client.lowercased()] }
        if let name = version.gameExecutableURL?.lastPathComponent.lowercased() { names.append(name) }
        var folders = [game.path, game.resolvingSymlinksInPath().path]
        // Inside the bottle, Wine can use the C: drive instead.
        for drive in [bottle, bottle.resolvingSymlinksInPath()].map({ $0.path + "/drive_c/" }) {
            folders += folders.filter { $0.hasPrefix(drive) }.map { "C:/" + $0.dropFirst(drive.count) }
        }
        let paths = folders.flatMap { folder in names.map { folder.lowercased() + "/" + $0 } }
        return commands.contains { command in
            let command = command.replacingOccurrences(of: "\\", with: "/").lowercased()
            return paths.contains { command.contains($0) }
        }
    }

    // A 64-bit game is listed by its Mac path only, like any document would be,
    // so check which program is really running it.
    private static func isRunningBundledWine(_ processID: Int32, root: String?) -> Bool {
        guard let root, !root.isEmpty else { return false }
        var buffer = [UInt8](repeating: 0, count: 4 * Int(MAXPATHLEN))
        let length = Int(proc_pidpath(processID, &buffer, UInt32(buffer.count)))
        guard length > 0 else { return false }
        let path = String(decoding: buffer.prefix(length), as: UTF8.self).lowercased()
        return [root, URL(fileURLWithPath: root).resolvingSymlinksInPath().path]
            .contains { path.hasPrefix($0.lowercased() + "/") }
    }

    static func currentProcessIDs() -> Set<Int32>? {
        processIDs(applicationProcessesOnly: false)
    }

    static func currentApplicationProcessIDs() -> Set<Int32>? {
        processIDs(applicationProcessesOnly: true)
    }

    /// Wine processes that belong to one bottle, optionally only those running `executable`.
    /// Wine overwrites its environment, but every process keeps files open in the
    /// server folder, which Wine names after the bottle's device and inode.
    static func processIDs(inBottle bottle: URL, running executable: String? = nil) -> Set<Int32>? {
        var info = stat()
        guard stat(bottle.path, &info) == 0 else { return [] }
        guard let processList = processList() else { return nil }
        let root = BundledWineRuntime.rootURL()?.path
        var candidates = processIDs(in: processList, runtimeRoot: root) { isRunningBundledWine($0, root: root) }
        if let executable {
            candidates = matchingProcessIDs(in: processList) { $0.lowercased().contains(executable.lowercased()) }
        }
        candidates.remove(ProcessInfo.processInfo.processIdentifier)
        guard !candidates.isEmpty else { return [] }
        // lsof reports an error if any process has exited, so ignore its status.
        guard let result = try? ProcessRunner.run(
            executablePath: "/usr/sbin/lsof",
            arguments: ["-n", "-P", "-Fpn", "-p", candidates.sorted().map(String.init).joined(separator: ",")],
            timeout: 10
        ) else { return nil }
        let device = UInt64(UInt32(bitPattern: info.st_dev))
        let folder = "/.wine-\(getuid())/server-\(String(device, radix: 16))-\(String(info.st_ino, radix: 16))"
        return processIDs(inOpenFiles: result.stdout, serverFolder: folder)
    }

    static func processIDs(inOpenFiles output: String, serverFolder: String) -> Set<Int32> {
        var result: Set<Int32> = []
        var current: Int32?
        for line in output.split(whereSeparator: \.isNewline) {
            if line.first == "p" { current = Int32(line.dropFirst()) }
            if line.first == "n", let current, line.hasSuffix(serverFolder) || line.contains(serverFolder + "/") {
                result.insert(current)
            }
        }
        return result
    }

    private static func processList() -> String? {
        guard let result = try? ProcessRunner.runWithBoundedOutput(
            executablePath: "/bin/ps",
            arguments: ["-axo", "pid=,command="],
            timeout: 5
        ), result.exitCode == 0 else {
            return nil
        }
        return result.stdout
    }

    private static func processIDs(applicationProcessesOnly: Bool) -> Set<Int32>? {
        guard let processList = processList() else { return nil }
        let root = BundledWineRuntime.rootURL()?.path
        let runsWine: (Int32) -> Bool = { isRunningBundledWine($0, root: root) }
        return applicationProcessesOnly
            ? applicationProcessIDs(in: processList, runtimeRoot: root, runsWine: runsWine)
            : processIDs(in: processList, runtimeRoot: root, runsWine: runsWine)
    }

    static func processIDs(
        in processList: String, runtimeRoot: String?, runsWine: (Int32) -> Bool = { _ in false }
    ) -> Set<Int32> {
        let root = normalizedRuntimeRoot(runtimeRoot)
        return Set(processes(in: processList) { processID, command in
            isWineProcess(command, runtimeRoot: root)
                || (command.lowercased().contains(".exe") && runsWine(processID))
        }.keys)
    }

    static func applicationProcessIDs(
        in processList: String, runtimeRoot: String?, runsWine: (Int32) -> Bool = { _ in false }
    ) -> Set<Int32> {
        Set(applicationProcesses(in: processList, runtimeRoot: runtimeRoot, runsWine: runsWine).keys)
    }

    private static func applicationProcesses(
        in processList: String, runtimeRoot: String?, runsWine: (Int32) -> Bool
    ) -> [Int32: String] {
        let root = normalizedRuntimeRoot(runtimeRoot)
        return processes(in: processList) { processID, command in
            isWineApplicationProcess(command)
                && (isWineProcess(command, runtimeRoot: root) || runsWine(processID))
        }
    }

    private static func matchingProcessIDs(in processList: String, where matches: (String) -> Bool) -> Set<Int32> {
        Set(processes(in: processList) { matches($1) }.keys)
    }

    private static func processes(in processList: String, where matches: (Int32, String) -> Bool) -> [Int32: String] {
        var result: [Int32: String] = [:]
        for line in processList.split(whereSeparator: \Character.isNewline) {
            let fields = line.split(maxSplits: 1, whereSeparator: \Character.isWhitespace)
            guard fields.count == 2, let processID = Int32(fields[0]) else { continue }
            let command = String(fields[1])
            if matches(processID, command) { result[processID] = command }
        }
        return result
    }

    private static func normalizedRuntimeRoot(_ runtimeRoot: String?) -> String? {
        runtimeRoot?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
    }

    private static func isWineApplicationProcess(_ command: String) -> Bool {
        let executableNames = command
            .split { $0.isWhitespace || $0 == "\"" || $0 == "'" }
            .map { executableName(String($0)) }
            .filter { $0.hasSuffix(".exe") }

        return executableNames.contains {
            !wineWindowsExecutables.contains($0) && !["wowsilicon-audio.exe", "mop-window.exe"].contains($0)
        }
    }

    private static func isWineProcess(_ command: String, runtimeRoot: String?) -> Bool {
        let normalizedCommand = command.lowercased()

        if let runtimeRoot, !runtimeRoot.isEmpty,
           normalizedCommand.contains(runtimeRoot) {
            return true
        }

        if normalizedCommand.contains("rosettax87")
            || normalizedCommand.contains("x87sidecar") {
            return true
        }

        let executable = command
            .split(whereSeparator: \Character.isWhitespace)
            .first
            .map(String.init)?
            .trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
        if let executable {
            let name = executableName(executable)
            if wineHostExecutables.contains(name) {
                return true
            }
            if wineWindowsExecutables.contains(name) {
                return true
            }
        }

        return looksLikeWindowsExecutable(normalizedCommand)
    }

    private static func executableName(_ value: String) -> String {
        value
            .replacingOccurrences(of: "\\", with: "/")
            .split(separator: "/")
            .last
            .map(String.init)?
            .lowercased() ?? ""
    }

    private static func looksLikeWindowsExecutable(_ command: String) -> Bool {
        guard command.contains(".exe") else { return false }

        let characters = Array(command)
        guard characters.count >= 4 else { return false }

        for index in 0..<(characters.count - 2) {
            if characters[index].isLetter,
               characters[index + 1] == ":",
               characters[index + 2] == "\\" {
                return true
            }
        }

        return command.contains("\\\\")
    }
}

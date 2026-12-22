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
        var candidates = processIDs(in: processList, runtimeRoot: BundledWineRuntime.rootURL()?.path)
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
        let runtimeRoot = BundledWineRuntime.rootURL()?.path
        return applicationProcessesOnly
            ? applicationProcessIDs(in: processList, runtimeRoot: runtimeRoot)
            : processIDs(in: processList, runtimeRoot: runtimeRoot)
    }

    static func processIDs(in processList: String, runtimeRoot: String?) -> Set<Int32> {
        matchingProcessIDs(in: processList) { command in
            isWineProcess(command, runtimeRoot: normalizedRuntimeRoot(runtimeRoot))
        }
    }

    static func applicationProcessIDs(in processList: String, runtimeRoot: String?) -> Set<Int32> {
        matchingProcessIDs(in: processList) { command in
            isWineProcess(command, runtimeRoot: normalizedRuntimeRoot(runtimeRoot))
                && isWineApplicationProcess(command)
        }
    }

    private static func matchingProcessIDs(
        in processList: String,
        where matches: (String) -> Bool
    ) -> Set<Int32> {
        return Set(processList.split(whereSeparator: \Character.isNewline).compactMap { line in
            let fields = line.split(maxSplits: 1, whereSeparator: \Character.isWhitespace)
            guard fields.count == 2,
                  let processID = Int32(fields[0]) else {
                return nil
            }

            let command = String(fields[1])
            return matches(command) ? processID : nil
        })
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
            !wineWindowsExecutables.contains($0) && $0 != "wowsilicon-audio.exe"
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

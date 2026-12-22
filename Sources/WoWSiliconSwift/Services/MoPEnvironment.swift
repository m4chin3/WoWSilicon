import Foundation
import Darwin

struct SetupError: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

struct MoPEnvironment {
    let home: URL
    let resources: URL
    let game: URL
    private let fm = FileManager.default
    static let client = "Wow-64-rebuffed.exe"
    var prefix: URL { home.appendingPathComponent("WoWSilicon-MoP") }
    var logs: URL { home.appendingPathComponent("Library/Logs/Whitemane-MoP") }
    var runtime: URL { resources.appendingPathComponent("Wine") }
    var helper: URL { resources.appendingPathComponent("mop-window.exe") }
    var config: URL { game.appendingPathComponent("WTF/Config.wtf") }

    static func isClient(_ folder: URL) -> Bool {
        [client, "rebuffed.dll", "Data/rebuffed.mpq"].allSatisfy {
            FileManager.default.isReadableFile(atPath: folder.appendingPathComponent($0).path)
        }
    }

    static func discoverDefaultClient() -> URL? {
        let fileManager = FileManager.default
        let folder = fileManager.homeDirectoryForCurrentUser.appendingPathComponent("Library/Games/Whitemane")
        if isClient(folder) {
            return folder.appendingPathComponent(client)
        }
        guard let candidates = try? fileManager.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: nil, options: .skipsHiddenFiles
        ) else { return nil }
        let matches = candidates.filter(isClient)
        guard matches.count == 1, let match = matches.first else { return nil }
        return match.appendingPathComponent(client)
    }

    func validate() throws {
        guard Self.isClient(game) else {
            throw SetupError("Choose the MoP folder containing Wow-64-rebuffed.exe, rebuffed.dll and Data/rebuffed.mpq.")
        }
        for name in ["bin/wine", "bin/wineserver", "lib/external/libfreetype.6.dylib",
                     "lib/external/libgnutls.30.dylib", "lib/wine/x86_64-windows/d3d9.dll"] {
            guard fm.isReadableFile(atPath: runtime.appendingPathComponent(name).path) else {
                throw SetupError("The bundled Wine installation is incomplete. Copy the full app from the disk image again.")
            }
        }
        guard fm.isReadableFile(atPath: helper.path) else {
            throw SetupError("The bundled window helper is missing. Copy the full app again.")
        }
    }

    private func privateDirectory(_ folder: URL) throws {
        try fm.createDirectory(at: folder, withIntermediateDirectories: true,
                               attributes: [.posixPermissions: 0o700])
    }

    func withLock(_ body: (FileHandle) throws -> Void) throws {
        try privateDirectory(logs)
        let fd = open(logs.appendingPathComponent("launcher.lock").path,
                      O_CREAT | O_RDWR | O_NOFOLLOW | O_CLOEXEC, 0o600)
        guard fd >= 0 else { throw SetupError("Unable to open the MoP launch lock.") }
        defer { close(fd) }
        guard flock(fd, LOCK_EX | LOCK_NB) == 0 else {
            throw SetupError("Whitemane MoP is already running. Quit the game before starting it again.")
        }
        let url = logs.appendingPathComponent("wine-\(UUID().uuidString).log")
        guard fm.createFile(atPath: url.path, contents: nil, attributes: [.posixPermissions: 0o600])
            else { throw SetupError("Unable to create the Wine log.") }
        let log = try FileHandle(forWritingTo: url)
        defer { try? log.close() }
        try body(log)
    }

    func environment(settings: VersionSettings? = nil, window: MoPOptions.Window = .borderless) -> [String: String] {
        let excluded = ["WINE", "WOWSILICON_", "ROSETTA_", "X87_", "DYLD_", "DXVK_",
                        "VK_", "MVK_", "MTL_", "MOP_"]
        var env = ProcessInfo.processInfo.environment.filter { entry in
            !excluded.contains(where: { entry.key.hasPrefix($0) })
        }
        env["WINEPREFIX"] = prefix.path
        env["DYLD_FALLBACK_LIBRARY_PATH"] = runtime.appendingPathComponent("lib/external").path
        env["WINEDEBUG"] = "-all,err+all"
        // The audio driver otherwise polls the stable launcher's global files.
        env["WOWSILICON_SPATIAL_AUDIO_CONTROL"] = prefix.appendingPathComponent("spatial-audio-mode").path
        env["WOWSILICON_NORMALIZE_AUDIO_CONTROL"] = prefix.appendingPathComponent("normalize-audio").path
        if let settings {
            if !settings.audioOutputDeviceID.isEmpty { env["WOWSILICON_FOLLOW_SYSTEM_OUTPUT"] = "0" }
            if !settings.audioInputDeviceID.isEmpty { env["WOWSILICON_FOLLOW_SYSTEM_INPUT"] = "0" }
            for (key, value) in BundledWineRuntime.parseEnvironmentVariables(settings.environmentVariables) {
                guard key == "WINEDEBUG" || !excluded.contains(where: { key.uppercased().hasPrefix($0) }) else { continue }
                env[key] = value
            }
            env["WOWSILICON_SPATIAL_AUDIO_MODE"] = settings.spatializeStereo ? "fixed" : "off"
            env["WOWSILICON_NORMALIZE_AUDIO"] = settings.normalizeAudio ? "1" : "0"
        }
        env["MOP_MOVABLE"] = window.helperValue
        return env
    }

    func start(_ executable: String, _ arguments: [String], log: FileHandle,
               settings: VersionSettings? = nil, window: MoPOptions.Window = .borderless) throws -> Process {
        let task = Process()
        task.executableURL = runtime.appendingPathComponent("bin/\(executable)")
        task.currentDirectoryURL = game
        task.arguments = arguments
        task.environment = environment(settings: settings, window: window)
        task.standardInput = FileHandle.nullDevice
        task.standardOutput = log
        task.standardError = log
        do { try task.run() } catch {
            throw SetupError("Could not start bundled Wine. Check that Rosetta is installed. \(error.localizedDescription)")
        }
        return task
    }

    func prefixReady() throws -> Bool {
        let shared = home.appendingPathComponent("WoWSilicon").resolvingSymlinksInPath()
        guard (try? fm.destinationOfSymbolicLink(atPath: prefix.path)) == nil,
              prefix.resolvingSymlinksInPath() != shared else {
            throw SetupError("The MoP bottle must be separate from the Wrath bottle. Remove the link at ~/WoWSilicon-MoP.")
        }
        guard fm.fileExists(atPath: prefix.path) else { return false }
        if try fm.contentsOfDirectory(atPath: prefix.path).isEmpty { return false }
        let registry = prefix.appendingPathComponent("system.reg")
        let drive = prefix.appendingPathComponent("drive_c")
        guard (try? drive.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true,
              drive.resolvingSymlinksInPath().deletingLastPathComponent().path == prefix.resolvingSymlinksInPath().path,
              let file = try? FileHandle(forReadingFrom: registry) else {
            throw SetupError("The MoP bottle is incomplete. Quit Wine and move ~/WoWSilicon-MoP aside to create a fresh one.")
        }
        defer { try? file.close() }
        let header = String(decoding: file.readData(ofLength: 512), as: UTF8.self)
        guard header.split(whereSeparator: { $0.isNewline }).contains("#arch=win64") else {
            throw SetupError("Expected a 64-bit bottle at ~/WoWSilicon-MoP. Existing files were left alone.")
        }
        return true
    }

    func preparePrefix(log: FileHandle) throws {
        if try prefixReady() { return }
        try privateDirectory(prefix)
        let boot = try start("wine", ["wineboot", "--init"], log: log)
        boot.waitUntilExit()
        // Wait for the new server to finish writing its registry before validation.
        let server = try start("wineserver", ["-w"], log: log)
        server.waitUntilExit()
        guard boot.terminationStatus == 0, server.terminationStatus == 0, try prefixReady() else {
            throw SetupError("Wine could not initialize the MoP bottle. See the latest Wine log.")
        }
    }

    // Seed an untouched client only. An existing working config stays byte-for-byte intact.
    func prepareDisplay(options: MoPOptions = MoPOptions()) throws {
        let folder = config.deletingLastPathComponent()
        guard (try? fm.destinationOfSymbolicLink(atPath: folder.path)) == nil,
              (try? fm.destinationOfSymbolicLink(atPath: config.path)) == nil else {
            throw SetupError("The MoP settings folder or Config.wtf is linked. Use a separate local WTF folder.")
        }
        let exists = fm.fileExists(atPath: config.path)
        let data = exists ? try Data(contentsOf: config) : Data()
        guard let text = String(data: data, encoding: .utf8) else {
            throw SetupError("Could not read Config.wtf as UTF-8. The file was left untouched.")
        }
        let eol = text.contains("\r\n") || text.isEmpty ? "\r\n" : "\n"
        // Keep each line's own ending, since the file can mix them.
        var lines: [String] = [], endings: [String] = []
        var rest = text[...]
        while let end = rest.firstIndex(where: \.isNewline) {
            lines.append(String(rest[..<end]))
            endings.append(String(rest[end]))
            rest = rest[rest.index(after: end)...]
        }
        if !rest.isEmpty {
            lines.append(String(rest))
            endings.append("")
        }
        func key(_ line: String) -> String? {
            let parts = line.split(maxSplits: 2, whereSeparator: { $0.isWhitespace })
            return parts.count == 3 && parts[0].lowercased() == "set" ? parts[1].lowercased() : nil
        }
        let keys = Set(lines.compactMap(key))
        let fresh = keys.isDisjoint(with: ["gxapi", "gxwindow", "gxresolution", "videooptionsversion"])
        var defaults = [("gxApi","D3D9"), ("gxWindow","1"), ("gxMaximize","0"), ("hwDetect","0")]
        if fresh {
            defaults += [("videoOptionsVersion","5"), ("gxRefresh","60/1"), ("reflectionMode","0"),
                         ("groundEffectDist","110"), ("environmentDetail","75"), ("terrainLodDist","300"),
                         ("wmoLodDist","300"), ("terrainTextureLod","1")]
            defaults += MoPOptions.pandaDefaults.overrides
        }
        let overrides = options.overrides
        let managed = Set((["gxApi","gxWindow","gxMaximize","hwDetect"] + overrides.map { $0.0 }).map { $0.lowercased() })
        let overridden = Set(overrides.map { $0.0.lowercased() })
        defaults.removeAll { overridden.contains($0.0.lowercased()) }
        var changed = false
        for (name, value) in defaults + overrides {
            let target = "SET \(name) \"\(value)\""
            let matches = lines.indices.filter { key(lines[$0]) == name.lowercased() }
            if !matches.isEmpty {
                if managed.contains(name.lowercased()) {
                    for i in matches where lines[i].lowercased() != target.lowercased() {
                        lines[i] = target
                        changed = true
                    }
                }
            } else {
                if endings.last == "" { endings[endings.count - 1] = eol }
                lines.append(target)
                endings.append(eol)
                changed = true
            }
        }
        guard changed else { return }
        if exists {
            try privateDirectory(logs)
            let backup = logs.appendingPathComponent("Config-before-setup-\(UUID().uuidString).wtf")
            try data.write(to: backup, options: .withoutOverwriting)
            guard try Data(contentsOf: config) == data else {
                throw SetupError("MoP settings changed during setup. Quit the game and retry.")
            }
        } else {
            try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        try Data(zip(lines, endings).map { $0 + $1 }.joined().utf8).write(to: config, options: .atomic)
    }

    private func runAudioHelper(_ arguments: [String]) throws -> String {
        let helper = resources.appendingPathComponent("Audio/wowsilicon-audio.exe")
        guard fm.isReadableFile(atPath: helper.path) else { throw AudioOutputServiceError.helperMissing }
        let result = try ProcessRunner.run(executablePath: runtime.appendingPathComponent("bin/wine").path,
                                           arguments: [helper.path] + arguments,
                                           environment: environment(), currentDirectory: game, timeout: 20)
        guard result.exitCode == 0 else {
            throw SetupError("Could not access the selected MoP audio device. Try the system default.")
        }
        return result.stdout
    }

    func audioSnapshot() throws -> WineAudioSnapshot {
        try validate()
        guard prefix.resolvingSymlinksInPath().path != WineBottleService.currentBottleURL().resolvingSymlinksInPath().path,
              try prefixReady() else { throw SetupError("Launch MoP once to create its separate Wine bottle.") }
        return AudioOutputService.parseSnapshot(try runAudioHelper(["snapshot"]))
    }

    func launch(settings: VersionSettings, progress: @escaping (String, pid_t?) -> Void) throws {
        try validate()
        try withLock { log in
            // The lock ends with the launcher, but the game can outlive it.
            guard WineProcessMonitor.processIDs(inBottle: prefix, running: Self.client)?.isEmpty != false else {
                throw SetupError("Whitemane MoP is already running. Quit the game before starting it again.")
            }
            if try !prefixReady() { progress("Setting up Wine…", nil) }
            try preparePrefix(log: log)
            for args in AudioOutputService.savedDeviceArguments(outputID: settings.audioOutputDeviceID,
                                                                 inputID: settings.audioInputDeviceID) {
                _ = try runAudioHelper(args)
            }
            try prepareDisplay(options: settings.mopOptions)
            if settings.autoDeleteWdb {
                guard (try? fm.destinationOfSymbolicLink(atPath: game.appendingPathComponent("Cache").path)) == nil else {
                    throw SetupError("Cannot clear a linked Cache folder.")
                }
                _ = try LaunchService.cleanWDBIfEnabled(true, at: game)
            }
            // The full path lets WineProcessMonitor recognize the running game.
            let client = try start("wine", [game.appendingPathComponent(Self.client).path], log: log, settings: settings)
            progress("Starting MoP…", client.processIdentifier)
            do {
                let window = try start("wine", [helper.path], log: log, window: settings.mopOptions.window)
                while window.isRunning && client.isRunning { Thread.sleep(forTimeInterval: 0.25) }
                if window.isRunning { window.terminate() }
                window.waitUntilExit()
                if window.terminationStatus != 0 {
                    log.write(Data("Window helper exited with status \(window.terminationStatus)\n".utf8))
                }
            } catch {
                log.write(Data("Window helper: \(error.localizedDescription)\n".utf8))
            }
            progress("", client.processIdentifier)
            client.waitUntilExit()
            if client.terminationStatus != 0 {
                throw SetupError("MoP exited with status \(client.terminationStatus). Check the latest Wine log.")
            }
        }
    }
}

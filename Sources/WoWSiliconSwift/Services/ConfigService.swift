import Foundation

enum ConfigServiceError: LocalizedError {
    case gamePathMissing
    case readFailed(String)
    case writeFailed(String)

    var errorDescription: String? {
        switch self {
        case .gamePathMissing:
            return "Game path is not set. Configure it before applying graphics settings."
        case .readFailed(let details):
            return "Failed to read Config.wtf: \(details)"
        case .writeFailed(let details):
            return "Failed to write Config.wtf: \(details)"
        }
    }
}

struct ConfigService {

    // MARK: - Public API

    static func applyGraphicsSettings(for version: GameVersion, previous: GraphicsSettings? = nil) throws {
        guard version.supportsCustomGraphicsSettings, !version.pointsToMoP else { return }
        let gs = version.settings.graphicsSettings
        let configURL = try configFileURL(for: version)
        let exists = FileManager.default.fileExists(atPath: configURL.path)
        let original: String
        do {
            original = exists ? try String(contentsOf: configURL, encoding: .utf8) : ""
        } catch {
            throw ConfigServiceError.readFailed(error.localizedDescription)
        }
        var content = original

        // Preserve unrelated and non-preset values picked in game. Initial setup
        // and callers explicitly applying a full preset still write all controls.
        func changed<T: Equatable>(_ key: KeyPath<GraphicsSettings, T>) -> Bool {
            guard version.isWrath, let previous else { return true }
            return previous[keyPath: key] != gs[keyPath: key]
        }
        func set(_ key: String, _ value: String) {
            content = updateOrInsertSetting(content: content, key: key, value: value)
        }
        func remove(_ key: String) {
            content = removeSetting(content: content, key: key)
        }

        if changed(\.windowMode) {
            // Keep Wine in windowed mode. Maximizing gives borderless fullscreen.
            set("gxWindow", "1")
            set("gxMaximize", gs.windowMode == .fullscreen ? "1" : "0")
        }
        if changed(\.resolution) {
            if !gs.resolution.isEmpty {
                set("gxResolution", gs.resolution)
            } else if version.isWrath, previous != nil {
                remove("gxResolution")
            }
        }
        if changed(\.refreshRate) { set("gxRefresh", String(gs.refreshRate)) }
        if changed(\.vsync) { set("gxVSync", gs.vsync ? "1" : "0") }
        if version.isWrath {
            for (key, path) in fpsLimits where changed(path) {
                if let limit = gs[keyPath: path] {
                    set(key, String(limit))
                } else if previous != nil {
                    remove(key)
                }
            }
        }
        if changed(\.multisampling) {
            if let samples = gs.multisampling.configValue {
                set("gxMultisample", String(samples))
                set("gxMultisampleQuality", "0.000000")
                set("gxColorBits", "24")
                set("gxDepthBits", "24")
            } else {
                remove("gxMultisample")
                remove("gxMultisampleQuality")
                remove("gxColorBits")
                remove("gxDepthBits")
            }
        }
        if changed(\.textureFiltering) {
            applyTextureFiltering(version: version, filtering: gs.textureFiltering, set: set)
        }
        if changed(\.specular) { set("specular", gs.specular ? "1" : "0") }
        if version.wowVersion != "1.12.1", changed(\.projectedTextures) {
            set("projectedTextures", gs.projectedTextures ? "1" : "0")
        }
        if changed(\.viewDistance) { set("farclip", String(gs.viewDistance)) }
        if changed(\.groundEffectDensity) {
            applyGroundEffect(version: version, density: gs.groundEffectDensity, set: set, remove: remove)
        }
        if changed(\.weatherDensity) { set("weatherDensity", String(gs.weatherDensity)) }
        if changed(\.particleDensity) {
            set("particleDensity", String(format: "%.1f", locale: Locale(identifier: "en_US_POSIX"), gs.particleDensity))
        }
        if changed(\.shadowQuality) {
            applyShadowSettings(version: version, quality: gs.shadowQuality, set: set, remove: remove)
        }
        if content != original {
            if exists {
                guard try String(contentsOf: configURL, encoding: .utf8) == original else {
                    throw ConfigServiceError.writeFailed("The game changed its settings. Reopen Options and try again.")
                }
            } else {
                try FileManager.default.createDirectory(at: configURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            }
            try content.write(to: configURL, atomically: true, encoding: .utf8)
        }
        if changed(\.backend) || changed(\.hdrEnabled) {
            try applyMtld3dSettings(for: version)
        }
    }

    static func applyMtld3dSettings(for version: GameVersion) throws {
        guard !version.isMoP, !version.pointsToMoP else { return }
        guard let gameURL = version.gameDirectoryURL else { return }
        let configURL = gameURL.appendingPathComponent("mtld3d.conf", isDirectory: false)
        guard FileManager.default.fileExists(atPath: configURL.path) else { return }

        do {
            let content = try String(contentsOf: configURL, encoding: .utf8)
            let graphics = version.settings.graphicsSettings
            let hdrEnabled = graphics.backend == .mtld3d && graphics.hdrEnabled
            let updated = updateMtld3dSetting(
                content: content,
                key: "color.hdr.enable",
                value: hdrEnabled ? "true" : "false"
            )
            try updated.write(to: configURL, atomically: true, encoding: .utf8)
        } catch {
            throw ConfigServiceError.writeFailed("Failed to update mtld3d.conf: \(error.localizedDescription)")
        }
    }

    static func updateMtld3dSetting(content: String, key: String, value: String) -> String {
        var lines = content.components(separatedBy: .newlines)
        let replacement = "\(key) = \(value)"

        if let index = lines.firstIndex(where: { line in
            var candidate = line.trimmingCharacters(in: .whitespaces)
            if candidate.hasPrefix("#") {
                candidate.removeFirst()
                candidate = candidate.trimmingCharacters(in: .whitespaces)
            }
            guard let rawKey = candidate.split(separator: "=", maxSplits: 1).first else {
                return false
            }
            return String(rawKey).trimmingCharacters(in: .whitespaces) == key
        }) {
            lines[index] = replacement
        } else {
            if lines.last?.isEmpty == false {
                lines.append("")
            }
            lines.append(replacement)
        }
        return lines.joined(separator: "\n")
    }

    static func readGraphicsSettings(for version: GameVersion) -> GraphicsSettings {
        guard version.supportsCustomGraphicsSettings, !version.pointsToMoP,
              let configURL = try? configFileURL(for: version),
              let content = try? String(contentsOf: configURL, encoding: .utf8) else {
            return version.settings.graphicsSettings
        }

        var gs = version.settings.graphicsSettings

        if let v = readSetting(content: content, key: "gxMaximize"), v == "0" || v == "1" {
            gs.windowMode = v == "1" ? .fullscreen : .windowed
        }
        if let v = readSetting(content: content, key: "gxResolution"),
           v.range(of: #"^[0-9]{2,5}x[0-9]{2,5}$"#, options: .regularExpression) != nil {
            gs.resolution = v
        }
        if let v = readSetting(content: content, key: "gxRefresh"), let i = Int(v), i > 0 {
            gs.refreshRate = i
        }
        if let v = readSetting(content: content, key: "gxVSync"), v == "0" || v == "1" {
            gs.vsync = v == "1"
        }

        // The game leaves these out while they have its default value.
        if version.isWrath {
            for (key, path) in fpsLimits {
                gs[keyPath: path] = readSetting(content: content, key: key)
                    .flatMap(Double.init).flatMap { Int(exactly: $0.rounded()) }.flatMap { $0 >= 0 ? $0 : nil }
            }
        }

        // Multisampling
        if let v = readSetting(content: content, key: "gxMultisample"), let n = Int(v) {
            switch n {
            case 2:  gs.multisampling = .x2
            case 4:  gs.multisampling = .x4
            case 8:  gs.multisampling = .x8
            case 0, 1: gs.multisampling = .off
            default: break
            }
        }

        // Texture filtering
        if version.wowVersion == "1.12.1" {
            if let aniso = readSetting(content: content, key: "anisotropic"), Int(aniso) ?? 0 > 1 {
                gs.textureFiltering = .anisotropicX16
            } else if let tri = readSetting(content: content, key: "trilinear") {
                gs.textureFiltering = tri == "1" ? .trilinear : .bilinear
            }
        } else {
            if let v = readSetting(content: content, key: "textureFilteringMode"), let n = Int(v) {
                if TextureFiltering.modes.indices.contains(n) {
                    gs.textureFiltering = version.isWrath || n < 2 ? TextureFiltering.modes[n] : .anisotropicX16
                }
            }
        }

        if let v = readSetting(content: content, key: "specular"), v == "0" || v == "1" {
            gs.specular = v == "1"
        }
        if let v = readSetting(content: content, key: "projectedTextures"), v == "0" || v == "1" {
            gs.projectedTextures = v == "1"
        }
        if let v = readSetting(content: content, key: "farclip"),
           let d = Double(v), let distance = Int(exactly: d.rounded(.towardZero)), distance > 0 {
            gs.viewDistance = distance
        }

        // Ground effects — map raw density value back to 0–3 scale
        let densityKey = version.wowVersion == "1.12.1" ? "frillDensity" : "groundEffectDensity"
        if let v = readSetting(content: content, key: densityKey), let n = Int(v), n >= 0 {
            switch n {
            case 0:        gs.groundEffectDensity = 0
            case 1..<32:   gs.groundEffectDensity = 1
            case 32..<48:  gs.groundEffectDensity = 2
            default:       gs.groundEffectDensity = 3
            }
        }

        if let v = readSetting(content: content, key: "weatherDensity"), let n = Int(v), (0...3).contains(n) {
            gs.weatherDensity = n
        }
        if let v = readSetting(content: content, key: "particleDensity"), let d = Double(v), (0...1).contains(d) {
            gs.particleDensity = d
        }

        // Shadows
        if let v = readSetting(content: content, key: "shadowLevel") ?? readSetting(content: content, key: "shadowlod") {
            switch v {
            case "0": gs.shadowQuality = .off
            case "1": gs.shadowQuality = .low
            case "2", "3", "4", "5": gs.shadowQuality = .high
            default: break
            }
        }

        return gs
    }

    // MARK: - Version-specific helpers

    private static var fpsLimits: [(String, WritableKeyPath<GraphicsSettings, Int?>)] {
        [("maxFPS", \.maxFPS), ("maxFPSBk", \.maxFPSBackground)]
    }

    private static func applyTextureFiltering(
        version: GameVersion,
        filtering: TextureFiltering,
        set: (String, String) -> Void
    ) {
        if version.wowVersion == "1.12.1" {
            switch filtering {
            case .bilinear:
                set("trilinear", "0")
                set("anisotropic", "1")
            case .trilinear:
                set("trilinear", "1")
                set("anisotropic", "1")
            case .anisotropicX2, .anisotropicX4, .anisotropicX8, .anisotropicX16:
                set("trilinear", "1")
                set("anisotropic", "16")
            }
        } else if let mode = TextureFiltering.modes.firstIndex(of: filtering) {
            set("textureFilteringMode", String(mode))
        }
    }

    private static func applyGroundEffect(
        version: GameVersion,
        density: Int,
        set: (String, String) -> Void,
        remove: (String) -> Void
    ) {
        let densityKey = version.wowVersion == "1.12.1" ? "frillDensity" : "groundEffectDensity"
        let distKey = "groundEffectDist"

        switch density {
        case 0:
            set(densityKey, "0")
            set(distKey, "0")
        case 1:
            set(densityKey, "16")
            set(distKey, "70")
        case 2:
            set(densityKey, "32")
            set(distKey, "100")
        default:
            set(densityKey, "64")
            set(distKey, "140")
        }
    }

    private static func applyShadowSettings(
        version: GameVersion,
        quality: ShadowQuality,
        set: (String, String) -> Void,
        remove: (String) -> Void
    ) {
        // 1.12.1 uses shadowlod; TBC/WotLK uses shadowLevel
        let key = version.wowVersion == "1.12.1" ? "shadowlod" : "shadowLevel"
        switch quality {
        case .off:
            set(key, "0")
        case .low:
            set(key, "1")
        case .high:
            set(key, "2")
        }
    }

    // MARK: - File helpers

    private static func configFileURL(for version: GameVersion) throws -> URL {
        let trimmed = version.gamePath.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let gameURL = version.gameDirectoryURL else { throw ConfigServiceError.gamePathMissing }

        // Write to the target of a linked WTF folder or file, so the link survives.
        return gameURL.appendingPathComponent("WTF/Config.wtf").resolvingSymlinksInPath()
    }

    private static func updateOrInsertSetting(content: String, key: String, value: String) -> String {
        let escapedKey = NSRegularExpression.escapedPattern(for: key)
        let pattern = "(?i)SET\\s+\(escapedKey)\\s+\"[^\"]*\""
        let regex = try? NSRegularExpression(pattern: pattern, options: [])
        let replacement = "SET \(key) \"\(value)\""

        if let regex = regex,
           regex.firstMatch(in: content, options: [], range: NSRange(content.startIndex..., in: content)) != nil {
            return regex.stringByReplacingMatches(
                in: content, options: [],
                range: NSRange(content.startIndex..., in: content),
                withTemplate: NSRegularExpression.escapedTemplate(for: replacement)
            )
        }

        var newContent = content
        let eol = content.contains("\r\n") ? "\r\n" : "\n"
        if !newContent.isEmpty && newContent.last?.isNewline != true { newContent += eol }
        newContent += replacement + eol
        return newContent
    }

    private static func removeSetting(content: String, key: String) -> String {
        let escapedKey = NSRegularExpression.escapedPattern(for: key)
        let pattern = "(?i)SET\\s+\(escapedKey)\\s+\"[^\"]*\""
        guard let regex = try? NSRegularExpression(pattern: pattern, options: []) else { return content }
        return regex.stringByReplacingMatches(
            in: content, options: [],
            range: NSRange(content.startIndex..., in: content),
            withTemplate: ""
        )
    }

    private static func readSetting(content: String, key: String) -> String? {
        let escapedKey = NSRegularExpression.escapedPattern(for: key)
        let pattern = "SET\\s+\(escapedKey)\\s+\"([^\"]*)\""
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        let range = NSRange(content.startIndex..., in: content)
        guard let match = regex.firstMatch(in: content, options: [], range: range),
              match.numberOfRanges > 1,
              let valueRange = Range(match.range(at: 1), in: content) else { return nil }
        return String(content[valueRange])
    }
}

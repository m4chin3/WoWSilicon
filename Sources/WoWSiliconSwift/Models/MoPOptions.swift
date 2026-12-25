import Foundation

// A missing selection leaves the game's current value alone. Only known 5.4.8
// values can enter Config.wtf, even when settings were edited outside the app.
struct MoPOptions: Codable, Equatable, Sendable {
    enum Window: String, CaseIterable, Codable, Sendable {
        case borderless = "Borderless · Current display"
        case fullHD = "Window · 1920 × 1080"
        case medium = "Window · 1600 × 900"
        case small = "Window · 1280 × 720"

        static let sizes: [Window] = [.fullHD, .medium, .small]

        var resolution: String {
            switch self {
            case .borderless: "Current display"
            case .fullHD: "1920 × 1080"
            case .medium: "1600 × 900"
            case .small: "1280 × 720"
            }
        }

        var helperValue: String? {
            switch self {
            case .borderless: nil
            case .fullHD: "1"
            case .medium: "2"
            case .small: "3"
            }
        }
    }

    struct Control: Sendable, Identifiable {
        let id: String
        let title: String
        let labels: [String]
        let values: [String]
        init(_ key: String, _ title: String, _ labels: [String], _ values: [String]? = nil) {
            self.id = key
            self.title = title
            self.labels = labels
            self.values = values ?? labels.indices.map(String.init)
        }

        func accepts(_ value: String) -> Bool {
            guard MoPOptions.fpsLimits.contains(where: { $0.id == id }) else { return values.contains(value) }
            return Int(value).map(FPSLimit.isValid) == true
        }
    }

    var window: Window = .borderless
    // Keep the original window key and raw values readable by earlier releases.
    var lastWindowedSize: Window?
    var isWindowed: Bool {
        get { window != .borderless }
        set {
            guard newValue != isWindowed else { return }
            if newValue {
                window = lastWindowedSize.flatMap { $0 == .borderless ? nil : $0 } ?? .fullHD
            } else {
                lastWindowedSize = window
                window = .borderless
            }
        }
    }

    var selections: [String: String] = [:]
    static let pandaDefaults = MoPOptions(selections: [
        "gxVSync": "0", "maxFPS": "100", "gxMultisample": "1",
        "textureQuality": "3", "textureFilteringMode": "5", "shadowMode": "1",
        "waterDetail": "1", "farclip": "600", "groundEffectDensity": "40",
        "weatherDensity": "1", "particleDensity": "40",
        "Sound_MusicVolume": "0.4", "Sound_AmbienceVolume": "0.6"
    ])

    enum Page {
        case graphics, audio

        var controls: [Control] {
            switch self {
            case .graphics: MoPOptions.graphics
            case .audio: MoPOptions.audio
            }
        }
    }

    mutating func restoreDefaults(for page: Page) {
        for control in page.controls {
            selections[control.id] = Self.pandaDefaults.selections[control.id]
        }
        if page == .graphics {
            window = Self.pandaDefaults.window
            lastWindowedSize = nil
        }
    }

    static let toggle = ["Off", "On"]
    static let display = [
        Control("gxVSync", "VSync", toggle)
    ]
    // These take any number instead of a value from a list.
    static let fpsLimits = [
        Control("maxFPS", "Foreground FPS Limit", []),
        Control("maxFPSBk", "Background FPS Limit", [])
    ]
    static let quality = [
        Control("textureQuality", "Texture Resolution", ["Low", "Fair", "Medium", "High"]),
        Control("textureFilteringMode", "Texture Filtering", ["Bilinear", "Trilinear", "2× anisotropic", "4× anisotropic", "8× anisotropic", "16× anisotropic"]),
        Control("gxMultisample", "Anti-Aliasing", ["Off", "2×", "4×", "8×"], ["1", "2", "4", "8"]),
        Control("shadowMode", "Shadows", ["0", "1", "2", "3"]),
        Control("projectedTextures", "Projected Textures", toggle),
        Control("waterDetail", "Water Detail", ["Low", "Fair", "Medium", "Ultra"])
    ]
    static let distance = [
        Control("farclip", "View Distance", ["600", "800", "1000", "1300"], ["600", "800", "1000", "1300"]),
        Control("groundEffectDensity", "Ground Effects", ["Low", "Fair", "Medium", "High", "Ultra"], ["16", "40", "64", "80", "128"]),
        Control("weatherDensity", "Weather", ["Off", "Low", "Medium", "High"]),
        Control("particleDensity", "Particle Density", ["10%", "40%", "60%", "80%", "100%"], ["10", "40", "60", "80", "100"])
    ]
    static let sound = [
        Control("Sound_EnableAllSound", "Game Sound", toggle),
        Control("Sound_EnableSoundWhenGameIsInBG", "Sound in Background", toggle),
        Control("Sound_EnableMusic", "Music", toggle)
    ]
    static let volumes = [("Master", "Master"), ("SFX", "Effects"), ("Music", "Music"), ("Ambience", "Ambience")].map { key, name in
        Control("Sound_\(key)Volume", "\(name) Volume",
                (0...10).map { "\($0 * 10)%" }, (0...10).map { String(Double($0) / 10) })
    }

    static let graphics = display + fpsLimits + quality + distance
    static let audio = sound + volumes

    private static let mipKeys = ["worldBaseMip", "terrainMipLevel", "componentTextureLevel"]
    private static let mipLevels = [["2","1","1"], ["1","1","1"], ["1","0","0"], ["0","0","0"]]

    struct GameValue: Sendable {
        let label: String
        let index: Int?
    }

    // Only read the numeric CVars used by this view. Never retain account data
    // or feed the displayed values back into the profile's launch overrides.
    static func gameValues(in game: URL) -> [String: GameValue] {
        let folder = game.appendingPathComponent("WTF")
        let file = folder.appendingPathComponent("Config.wtf")
        guard (try? folder.resourceValues(forKeys: [.isSymbolicLinkKey]))?.isSymbolicLink == false,
              let info = try? file.resourceValues(forKeys: [.isSymbolicLinkKey, .isRegularFileKey]),
              info.isSymbolicLink == false, info.isRegularFile == true,
              let text = try? String(contentsOf: file, encoding: .utf8) else { return [:] }
        let controls = graphics + audio
        let keys = Set((controls.map(\.id) + mipKeys).map { $0.lowercased() })
        var values: [String: Double] = [:]
        for line in text.split(whereSeparator: \.isNewline) {
            let fields = line.split(maxSplits: 2, whereSeparator: \.isWhitespace)
            guard fields.count == 3, fields[0].lowercased() == "set" else { continue }
            let key = fields[1].lowercased()
            guard keys.contains(key),
                  let value = Double(fields[2].trimmingCharacters(in: CharacterSet(charactersIn: " \t\""))),
                  value.isFinite, (0...1_000_000).contains(value) else { continue }
            values[key] = value
        }
        var result: [String: GameValue] = [:]
        let mips = mipKeys.map { values[$0.lowercased()] }
        if mips.contains(where: { $0 != nil }) {
            let matches = mipLevels.indices.filter { index in
                zip(mips, mipLevels[index]).allSatisfy { actual, expected in
                    actual == nil || actual == Double(expected)
                }
            }
            if matches.count == 1, let index = matches.first {
                values["texturequality"] = Double(index)
            } else {
                result["textureQuality"] = GameValue(label: matches.isEmpty ? "Custom" : "Partial", index: nil)
            }
        }
        for control in controls {
            guard let value = values[control.id.lowercased()], result[control.id] == nil else { continue }
            let numbers = control.values.map { Double($0) ?? 0 }
            let nearest = numbers.indices.min { abs(numbers[$0] - value) < abs(numbers[$1] - value) }
            let label: String
            if let nearest, abs(numbers[nearest] - value) < 0.00001 {
                label = control.labels[nearest]
            } else if control.id.hasSuffix("Volume") {
                label = "\(Int((value * 100).rounded()))%"
            } else {
                label = value.formatted(.number.precision(.fractionLength(0...2)))
            }
            result[control.id] = GameValue(label: label, index: nearest)
        }
        return result
    }

    var overrides: [(String, String)] {
        var result = [(String, String)]()
        for control in Self.graphics + Self.audio {
            guard let value = selections[control.id], control.accepts(value) else { continue }
            if control.id == "textureQuality" {
                guard let index = control.values.firstIndex(of: value) else { continue }
                result.append(contentsOf: zip(Self.mipKeys, Self.mipLevels[index]))
            } else {
                result.append((control.id, value))
            }
        }
        return result
    }
}

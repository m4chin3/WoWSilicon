import Foundation

// A missing selection leaves the game's current value alone. Only known 5.4.8
// values can enter Config.wtf, even when settings were edited outside the app.
struct MoPOptions: Codable, Equatable, Sendable {
    enum Window: String, CaseIterable, Codable, Sendable {
        case borderless = "Borderless · Current display"
        case fullHD = "Window · 1920 × 1080"
        case medium = "Window · 1600 × 900"
        case small = "Window · 1280 × 720"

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
    }

    var window: Window = .borderless
    var selections: [String: String] = [:]
    static let toggle = ["Off", "On"]
    static let display = [
        Control("gxVSync", "VSync", toggle),
        Control("maxFPS", "Foreground FPS limit", ["30", "60", "90", "100", "120", "144", "165", "240"],
                ["30", "60", "90", "100", "120", "144", "165", "240"]),
        Control("maxFPSBk", "Background FPS limit", ["10", "15", "30", "60"], ["10", "15", "30", "60"])
    ]
    static let quality = [
        Control("textureQuality", "Texture resolution", ["Low", "Fair", "Medium", "High"]),
        Control("textureFilteringMode", "Texture filtering", ["Bilinear", "Trilinear", "2× anisotropic", "4× anisotropic", "8× anisotropic", "16× anisotropic"]),
        Control("gxMultisample", "Anti-aliasing", ["Off", "2×", "4×", "8×"], ["1", "2", "4", "8"]),
        Control("shadowMode", "Shadow mode", ["0", "1", "2", "3"]),
        Control("projectedTextures", "Projected textures", toggle),
        Control("waterDetail", "Water detail", ["Low", "Fair", "Medium", "Ultra"])
    ]
    static let distance = [
        Control("farclip", "View distance", ["600", "800", "1000", "1300"], ["600", "800", "1000", "1300"]),
        Control("groundEffectDensity", "Ground effects", ["Low", "Fair", "Medium", "High", "Ultra"], ["16", "40", "64", "80", "128"]),
        Control("weatherDensity", "Weather", ["Off", "Low", "Medium", "High"]),
        Control("particleDensity", "Particle density", ["10%", "40%", "60%", "80%", "100%"], ["10", "40", "60", "80", "100"])
    ]
    static let audio = [
        Control("Sound_EnableAllSound", "Game sound", toggle),
        Control("Sound_EnableSoundWhenGameIsInBG", "Sound in background", toggle),
        Control("Sound_EnableMusic", "Music", toggle)
    ] + [("Master", "Master"), ("SFX", "Effects"), ("Music", "Music"), ("Ambience", "Ambience")].map { key, name in
        Control("Sound_\(key)Volume", "\(name) volume",
                (0...10).map { "\($0 * 10)%" }, (0...10).map { String(Double($0) / 10) })
    }

    var overrides: [(String, String)] {
        var result = [(String, String)]()
        for control in Self.display + Self.quality + Self.distance + Self.audio {
            guard let value = selections[control.id], control.values.contains(value) else { continue }
            if control.id == "textureQuality" {
                let mip = value == "0" || value == "1" ? "1" : "0"
                result += [("worldBaseMip", value == "0" ? "2" : value == "3" ? "0" : "1"),
                           ("terrainMipLevel", mip), ("componentTextureLevel", mip)]
            } else {
                result.append((control.id, value))
            }
        }
        return result
    }
}

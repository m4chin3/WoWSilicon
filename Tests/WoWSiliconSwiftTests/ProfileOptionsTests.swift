import XCTest
@testable import WoWSiliconSwift

final class ProfileOptionsTests: XCTestCase {
    private let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    private var game: URL { root.appendingPathComponent("Games/Mists") }
    private var env: MoPEnvironment { MoPEnvironment(home: root, resources: root, game: game) }

    override func setUpWithError() throws {
        try FileManager.default.createDirectory(at: game.appendingPathComponent("WTF"), withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: root)
    }

    func testCompatibilitySwitchIsExclusiveAndPreservesOtherMods() throws {
        var version = try XCTUnwrap(VersionManager.defaultVersions["wrathsilicon"])
        version.gamePath = game.path
        let list = game.appendingPathComponent("dlls.txt")
        let mods = game.appendingPathComponent("mods")
        try FileManager.default.createDirectory(at: mods, withIntermediateDirectories: true)
        try Data().write(to: game.appendingPathComponent(SiliconPatchSelection.loader))
        let old = "# keep\r\nmods/custom.dll\r\nmods/libSiliconPatch.dll\r\nmods/winerosetta.dll\r\n"
        try Data(old.utf8).write(to: list)
        XCTAssertThrowsError(try SiliconPatchSelection.setCompatibility(true, for: version))
        XCTAssertEqual(try Data(contentsOf: list), Data(old.utf8))
        try Data().write(to: game.appendingPathComponent("rebuffed.dll"))
        try SiliconPatchSelection.setCompatibility(true, for: version)
        XCTAssertTrue(SiliconPatchSelection.compatibilitySelected(version))
        let enabled = try String(contentsOf: list, encoding: .utf8)
        XCTAssertEqual(enabled, "mods/winerosetta.dll\r\nmods/\(SiliconPatchSelection.skinLevels)\r\n# keep\r\nmods/custom.dll\r\n")
        try SiliconPatchSelection.setCompatibility(false, for: version)
        XCTAssertFalse(SiliconPatchSelection.compatibilitySelected(version))
        XCTAssertEqual(try String(contentsOf: list, encoding: .utf8), "mods/winerosetta.dll\r\n# keep\r\nmods/custom.dll\r\n")
        try Data([7]).write(to: mods.appendingPathComponent(SiliconPatchSelection.skinLevels))
        XCTAssertThrowsError(try SiliconPatchSelection.setCompatibility(true, for: version))
        XCTAssertFalse(SiliconPatchSelection.compatibilitySelected(version))
        try Data().write(to: game.appendingPathComponent(MoPEnvironment.client))
        XCTAssertFalse(SiliconPatchSelection.isRebuffedWrath(version))
        XCTAssertThrowsError(try SiliconPatchSelection.setCompatibility(true, for: version))
    }

    func testMoPSettingsPersistAndOnlySelectedKeysChange() throws {
        var profile = try XCTUnwrap(VersionManager.profileTemplates["pandasilicon"])
        profile.settings.mopOptions.window = .small
        profile.settings.mopOptions.selections = [
            "textureQuality":"3", "textureFilteringMode":"5", "Sound_MasterVolume":"0.7",
            "gxVSync":"1", "particleDensity":"60", "maxFPS":"100", "farclip":"bogus", "other":"value"
        ]
        let roundTrip = try JSONDecoder().decode(GameVersion.self, from: JSONEncoder().encode(profile))
        XCTAssertEqual(profile.settings.mopOptions, roundTrip.settings.mopOptions)
        let text = "SET gxApi \"D3D9\"\r\nSET farclip \"800\"\r\nSET textureFilteringMode \"0\"\r\nSET worldBaseMip \"1\"\r\n"
        try Data(text.utf8).write(to: env.config)
        try env.prepareDisplay(options: roundTrip.settings.mopOptions)
        let updated = try String(contentsOf: env.config, encoding: .utf8)
        for setting in ["farclip \"800\"", "worldBaseMip \"0\"", "terrainMipLevel \"0\"",
                        "componentTextureLevel \"0\"", "textureFilteringMode \"5\"", "gxVSync \"1\"",
                        "Sound_MasterVolume \"0.7\"", "particleDensity \"60\"", "maxFPS \"100\""] {
            XCTAssertTrue(updated.contains("SET " + setting + "\r\n"), setting)
        }
        XCTAssertFalse(updated.contains("other"))
        try env.prepareDisplay(options: profile.settings.mopOptions)
        try env.prepareDisplay()
        XCTAssertEqual(try String(contentsOf: env.config, encoding: .utf8), updated)
        let backups = try FileManager.default.contentsOfDirectory(at: env.logs, includingPropertiesForKeys: nil)
        XCTAssertEqual(backups.count, 1)
        XCTAssertEqual(try Data(contentsOf: XCTUnwrap(backups.first)), Data(text.utf8))
    }

    func testMoPEnvironmentProtectsBottleAndRenderer() throws {
        var settings = VersionSettings()
        settings.environmentVariables = "WINEPREFIX=/wrong\nWINEDLLOVERRIDES=bad\nROSETTA_X87_PATH=bad\nMOP_MOVABLE=1\nTEST_VAR=ok\nWINEDEBUG=-all"
        settings.spatializeStereo = true
        settings.audioOutputDeviceID = "external"
        let values = env.environment(settings: settings)
        XCTAssertEqual(values["WINEPREFIX"], env.prefix.path)
        XCTAssertEqual(values["WOWSILICON_FOLLOW_SYSTEM_OUTPUT"], "0")
        XCTAssertNil(values["WOWSILICON_FOLLOW_SYSTEM_INPUT"])
        XCTAssertEqual(values["WOWSILICON_SPATIAL_AUDIO_CONTROL"], env.prefix.appendingPathComponent("spatial-audio-mode").path)
        XCTAssertEqual(values["WOWSILICON_NORMALIZE_AUDIO_CONTROL"], env.prefix.appendingPathComponent("normalize-audio").path)
        XCTAssertEqual(values["TEST_VAR"], "ok")
        XCTAssertEqual(values["WINEDEBUG"], "-all")
        XCTAssertEqual(values["WOWSILICON_SPATIAL_AUDIO_MODE"], "fixed")
        for key in ["WINEDLLOVERRIDES", "ROSETTA_X87_PATH", "MOP_MOVABLE"] { XCTAssertNil(values[key]) }
        XCTAssertEqual(env.environment(window: .small)["MOP_MOVABLE"], "3")
        XCTAssertEqual(env.environment(window: .fullHD)["MOP_MOVABLE"], "1")
        XCTAssertEqual(env.environment(window: .medium)["MOP_MOVABLE"], "2")
    }

    func testReadingGameValuesIsReadOnlyAndHandlesMissingAndCustomValues() throws {
        let lines = [
            "SET farclip \"600\"", "set FARCLIP \"875\"", "SET textureFilteringMode \"5\"",
            "SET Sound_MusicVolume \"0.40000000596\"", "SET componentTextureLevel \"0\"",
            "SET unknown \"1\"", "SET gxVSync \"nan\""
        ]
        let data = Data(lines.joined(separator: "\r\n").utf8)
        try data.write(to: env.config)
        let saved = MoPOptions.gameValues(in: game)
        XCTAssertEqual(saved["farclip"]?.label, "875")
        XCTAssertEqual(saved["farclip"]?.index, 1)
        XCTAssertEqual(saved["Sound_MusicVolume"]?.label, "40%")
        XCTAssertEqual(saved["textureFilteringMode"]?.label, "16× anisotropic")
        XCTAssertEqual(saved["textureQuality"]?.label, "Partial")
        XCTAssertNil(saved["gxVSync"])
        XCTAssertNil(saved["unknown"])
        XCTAssertEqual(try Data(contentsOf: env.config), data)
    }

    func testPandaDefaultsAndWindowModeRoundTrip() throws {
        var options = try XCTUnwrap(VersionManager.profileTemplates["pandasilicon"]?.settings.mopOptions)
        XCTAssertEqual(options.window, .borderless)
        XCTAssertEqual(options.selections["maxFPS"], "100")
        XCTAssertEqual(options.selections["textureQuality"], "3")
        XCTAssertEqual(options.selections["textureFilteringMode"], "5")
        options.isWindowed = true
        XCTAssertEqual(options.window, .fullHD)
        options.window = .medium
        options.isWindowed = false
        var loaded = try JSONDecoder().decode(MoPOptions.self, from: JSONEncoder().encode(options))
        loaded.isWindowed = true
        XCTAssertEqual(loaded.window, .medium)
        loaded.selections["Sound_MusicVolume"] = "0.8"
        loaded.selections["maxFPS"] = "30"
        loaded.restoreDefaults(for: .graphics)
        XCTAssertEqual(loaded.window, .borderless)
        XCTAssertEqual(loaded.selections["Sound_MusicVolume"], "0.8")
        loaded.restoreDefaults(for: .audio)
        XCTAssertEqual(loaded, MoPOptions.pandaDefaults)
        try env.prepareDisplay(options: loaded)
        let saved = MoPOptions.gameValues(in: game)
        XCTAssertEqual(saved["textureQuality"]?.label, "High")
        XCTAssertEqual(saved["farclip"]?.label, "600")
        XCTAssertEqual(saved["gxVSync"]?.label, "Off")
    }
}

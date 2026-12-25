import XCTest
@testable import WoWSiliconSwift

final class ConfigServiceTests: XCTestCase {
    private var tempURLs: [URL] = []

    override func tearDownWithError() throws {
        for url in tempURLs {
            try? FileManager.default.removeItem(at: url)
        }
        tempURLs.removeAll()
        try super.tearDownWithError()
    }

    func testGraphicsSettingsFollowLinkedWTFFolder() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let game = root.appendingPathComponent("game"), shared = root.appendingPathComponent("shared")
        for folder in [game, shared] { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }
        try "SET realmName \"X\"\r\n".write(to: shared.appendingPathComponent("Config.wtf"), atomically: true, encoding: .utf8)
        let link = game.appendingPathComponent("WTF")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: shared)
        var version = try XCTUnwrap(VersionManager.defaultVersions["wrathsilicon"])
        version.gamePath = game.path
        version.settings.graphicsSettings.viewDistance = 500

        try ConfigService.applyGraphicsSettings(for: version)

        let text = try String(contentsOf: shared.appendingPathComponent("Config.wtf"), encoding: .utf8)
        XCTAssertTrue(text.contains("SET farclip \"500\"") && text.contains("SET realmName \"X\""))
        XCTAssertEqual(ConfigService.readGraphicsSettings(for: version).viewDistance, 500)
        XCTAssertNoThrow(try FileManager.default.destinationOfSymbolicLink(atPath: link.path))
    }

    func testApplyGraphicsSettingsWritesVanillaSpecificKeys() throws {
        let gameURL = try makeTemporaryDirectory()
        let settings = GraphicsSettings(
            windowMode: .fullscreen,
            resolution: "1920x1080",
            refreshRate: 120,
            vsync: true,
            multisampling: .x4,
            textureFiltering: .anisotropicX16,
            specular: false,
            projectedTextures: true,
            viewDistance: 377,
            groundEffectDensity: 1,
            weatherDensity: 2,
            particleDensity: 0.5,
            shadowQuality: .low
        )
        let version = makeVersion(wowVersion: "1.12.1", gamePath: gameURL.path, settings: settings)

        try ConfigService.applyGraphicsSettings(for: version)

        let content = try configContent(in: gameURL)
        XCTAssertTrue(content.contains(#"SET gxWindow "1""#))
        XCTAssertTrue(content.contains(#"SET gxMaximize "1""#))
        XCTAssertTrue(content.contains(#"SET gxResolution "1920x1080""#))
        XCTAssertTrue(content.contains(#"SET gxRefresh "120""#))
        XCTAssertTrue(content.contains(#"SET gxVSync "1""#))
        XCTAssertTrue(content.contains(#"SET gxMultisample "4""#))
        XCTAssertTrue(content.contains(#"SET trilinear "1""#))
        XCTAssertTrue(content.contains(#"SET anisotropic "16""#))
        XCTAssertTrue(content.contains(#"SET frillDensity "16""#))
        XCTAssertTrue(content.contains(#"SET shadowlod "1""#))
        XCTAssertFalse(content.contains("projectedTextures"))
    }

    func testApplyGraphicsSettingsWritesTBCAndWrathStyleKeys() throws {
        let gameURL = try makeTemporaryDirectory()
        let settings = GraphicsSettings(
            multisampling: .off,
            textureFiltering: .trilinear,
            projectedTextures: false,
            groundEffectDensity: 3,
            shadowQuality: .high
        )
        let version = makeVersion(wowVersion: "2.4.3", gamePath: gameURL.path, settings: settings)

        try ConfigService.applyGraphicsSettings(for: version)

        let content = try configContent(in: gameURL)
        XCTAssertFalse(content.contains("gxMultisample"))
        XCTAssertTrue(content.contains(#"SET textureFilteringMode "1""#))
        XCTAssertTrue(content.contains(#"SET projectedTextures "0""#))
        XCTAssertTrue(content.contains(#"SET groundEffectDensity "64""#))
        XCTAssertTrue(content.contains(#"SET groundEffectDist "140""#))
        XCTAssertTrue(content.contains(#"SET shadowLevel "2""#))
    }

    func testReadGraphicsSettingsReadsExistingConfig() throws {
        let gameURL = try makeTemporaryDirectory()
        let wtfURL = gameURL.appendingPathComponent("WTF", isDirectory: true)
        try FileManager.default.createDirectory(at: wtfURL, withIntermediateDirectories: true)
        try """
        SET gxMaximize "1"
        SET gxResolution "2560x1440"
        SET gxRefresh "144"
        SET gxVSync "1"
        SET gxMultisample "8"
        SET textureFilteringMode "5"
        SET specular "0"
        SET projectedTextures "1"
        SET farclip "1277"
        SET groundEffectDensity "32"
        SET weatherDensity "1"
        SET particleDensity "0.7"
        SET shadowLevel "1"
        """.write(to: wtfURL.appendingPathComponent("Config.wtf"), atomically: true, encoding: .utf8)
        let version = makeVersion(wowVersion: "3.3.5a", gamePath: gameURL.path)

        let settings = ConfigService.readGraphicsSettings(for: version)

        XCTAssertEqual(settings.windowMode, .fullscreen)
        XCTAssertEqual(settings.resolution, "2560x1440")
        XCTAssertEqual(settings.refreshRate, 144)
        XCTAssertTrue(settings.vsync)
        XCTAssertEqual(settings.multisampling, .x8)
        XCTAssertEqual(settings.textureFiltering, .anisotropicX16)
        XCTAssertFalse(settings.specular)
        XCTAssertTrue(settings.projectedTextures)
        XCTAssertEqual(settings.viewDistance, 1277)
        XCTAssertEqual(settings.groundEffectDensity, 2)
        XCTAssertEqual(settings.weatherDensity, 1)
        XCTAssertEqual(settings.particleDensity, 0.7)
        XCTAssertEqual(settings.shadowQuality, .low)
    }

    func testWrathFilteringModesRoundTripWithoutBreakingLegacyProfiles() throws {
        let root = try makeTemporaryDirectory()
        for (index, filtering) in TextureFiltering.modes.enumerated() {
            let settings = GraphicsSettings(textureFiltering: filtering)
            let data = try JSONEncoder().encode(settings)
            let decoded = try JSONDecoder().decode(GraphicsSettings.self, from: data)
            XCTAssertEqual(decoded, settings)
            let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
            if (2...4).contains(index) {
                XCTAssertNil(json["textureFiltering"])
                XCTAssertEqual(json["textureFilteringMode"] as? Int, index)
            }
            var profile = makeVersion(wowVersion: "3.3.5a", gamePath: root.path, settings: decoded)
            try ConfigService.applyGraphicsSettings(for: profile)
            XCTAssertTrue(try configContent(in: root).contains("SET textureFilteringMode \"\(index)\""))
            profile.settings.graphicsSettings.textureFiltering = .bilinear
            XCTAssertEqual(ConfigService.readGraphicsSettings(for: profile).textureFiltering, filtering)
        }
    }

    func testWrathReadsAreLocalAndEditsPreserveUnrelatedValues() throws {
        let root = try makeTemporaryDirectory()
        let folder = root.appendingPathComponent("WTF")
        let url = folder.appendingPathComponent("Config.wtf")
        var profile = makeVersion(wowVersion: "3.3.5a", gamePath: root.path,
                                  settings: GraphicsSettings(backend: .mtld3d, viewDistance: 1227))
        XCTAssertEqual(ConfigService.readGraphicsSettings(for: profile), profile.settings.graphicsSettings)
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.path))

        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let original = "SET textureFilteringMode \"4\"\r\nSET groundEffectDensity \"40\"\r\nSET farclip \"1277\"\r\nSET maxFPS \"60\"\r\nSET gxVSync \"0\"\r\n"
        try Data(original.utf8).write(to: url)
        let synced = ConfigService.readGraphicsSettings(for: profile)
        XCTAssertEqual(synced.textureFiltering, .anisotropicX8)
        XCTAssertEqual(synced.backend, .mtld3d)
        XCTAssertEqual(synced.viewDistance, 1277)
        XCTAssertEqual(try Data(contentsOf: url), Data(original.utf8))
        profile.settings.graphicsSettings = synced
        profile.settings.graphicsSettings.vsync = true
        try ConfigService.applyGraphicsSettings(for: profile, previous: synced)
        XCTAssertEqual(try configContent(in: root), original.replacingOccurrences(of: "gxVSync \"0\"", with: "gxVSync \"1\""))
    }

    func testWrathFPSLimitsFollowConfigAndOnlyChangeWhenEdited() throws {
        let root = try makeTemporaryDirectory()
        let folder = root.appendingPathComponent("WTF")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent("Config.wtf")
        try "SET maxFPSBk \"15\"\r\nSET farclip \"777\"\r\n".write(to: url, atomically: true, encoding: .utf8)
        var profile = makeVersion(wowVersion: "3.3.5a", gamePath: root.path, settings: GraphicsSettings(maxFPS: 90))

        // A missing value means the game's default, not the one saved in the launcher.
        var saved = ConfigService.readGraphicsSettings(for: profile)
        XCTAssertNil(saved.maxFPS)
        XCTAssertEqual(saved.maxFPSBackground, 15)

        profile.settings.graphicsSettings = saved
        profile.settings.graphicsSettings.maxFPS = 0
        try ConfigService.applyGraphicsSettings(for: profile, previous: saved)
        XCTAssertEqual(try configContent(in: root), "SET maxFPSBk \"15\"\r\nSET farclip \"777\"\r\nSET maxFPS \"0\"\r\n")

        saved = ConfigService.readGraphicsSettings(for: profile)
        XCTAssertEqual(saved.maxFPS, 0)
        profile.settings.graphicsSettings.maxFPSBackground = nil
        try ConfigService.applyGraphicsSettings(for: profile, previous: saved)
        XCTAssertNil(ConfigService.readGraphicsSettings(for: profile).maxFPSBackground)
        XCTAssertEqual(ConfigService.readGraphicsSettings(for: profile).maxFPS, 0)
        XCTAssertEqual(try JSONDecoder().decode(GraphicsSettings.self, from: JSONEncoder().encode(saved)), saved)

        // Applying a whole profile leaves limits it does not set, and other clients never get them.
        try "SET maxFPS \"60\"\r\n".write(to: url, atomically: true, encoding: .utf8)
        try ConfigService.applyGraphicsSettings(for: makeVersion(wowVersion: "3.3.5a", gamePath: root.path))
        XCTAssertTrue(try configContent(in: root).contains("SET maxFPS \"60\""))
        try ConfigService.applyGraphicsSettings(for: makeVersion(wowVersion: "2.4.3", gamePath: root.path, settings: GraphicsSettings(maxFPS: 90)))
        XCTAssertTrue(try configContent(in: root).contains("SET maxFPS \"60\""))
    }

    private func makeVersion(
        wowVersion: String,
        gamePath: String,
        settings: GraphicsSettings = GraphicsSettings()
    ) -> GameVersion {
        GameVersion(
            id: "test",
            displayName: "Test",
            wowVersion: wowVersion,
            gamePath: gamePath,
            executableName: "WoW.exe",
            supportsVanillaTweaks: wowVersion == "1.12.1",
            supportsDLLLoading: true,
            usesRosettaPatching: true,
            settings: VersionSettings(graphicsSettings: settings)
        )
    }

    private func configContent(in gameURL: URL) throws -> String {
        try String(contentsOf: gameURL.appendingPathComponent("WTF/Config.wtf"), encoding: .utf8)
    }

    private func makeTemporaryDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("WoWSiliconSwiftTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        tempURLs.append(url)
        return url
    }
}

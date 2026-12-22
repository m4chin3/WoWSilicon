import XCTest
@testable import WoWSiliconSwift

final class MoPProfileTests: XCTestCase {
    private let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)

    override func setUpWithError() throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: root)
    }

    func testLaunchKeepsEverySettingWithMixedLineEndings() throws {
        let env = MoPEnvironment(home: root, resources: root, game: root)
        try FileManager.default.createDirectory(at: env.config.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("SET gxApi \"D3D9\"\r\nSET maxFPS \"60\"\nSET realmName \"X\"\nSET last \"1\"".utf8).write(to: env.config)

        try env.prepareDisplay(options: .pandaDefaults)

        let text = String(decoding: try Data(contentsOf: env.config), as: UTF8.self)
        XCTAssertTrue(text.hasPrefix("SET gxApi \"D3D9\"\r\nSET maxFPS \"100\"\nSET realmName \"X\"\nSET last \"1\"\r\n"), text)
        XCTAssertTrue(text.hasSuffix("\"\r\n"))
    }

    func testRelocatedMoPAndWrongProfileAreProtected() throws {
        let folder = root.appendingPathComponent("Games on SSD")
        try FileManager.default.createDirectory(at: folder.appendingPathComponent("Data"), withIntermediateDirectories: true)
        var mop = try XCTUnwrap(VersionManager.profileTemplates["pandasilicon"])
        mop.id = "copy"
        mop.gamePath = folder.appendingPathComponent(MoPEnvironment.client).path
        XCTAssertFalse(PatchingStatusChecker.evaluateGamePatch(for: mop).applied)
        for name in [MoPEnvironment.client, "rebuffed.dll", "Data/rebuffed.mpq"] {
            try Data().write(to: folder.appendingPathComponent(name))
        }
        let status = PatchingStatusChecker.evaluateGamePatch(for: mop)
        XCTAssertTrue(status.applied)
        XCTAssertFalse(status.actionable)
        XCTAssertFalse(mop.supportsDLLLoading || mop.usesRosettaPatching || mop.supportsCustomGraphicsSettings)
        XCTAssertEqual(mop.settings.x87Backend, .disabled)
        XCTAssertTrue(mop.supportsAddons)
        for var profile in [mop, VersionManager.genericD3D9Template, try XCTUnwrap(VersionManager.defaultVersions["wrathsilicon"])] {
            profile.gamePath = mop.gamePath
            XCTAssertThrowsError(try PatchService.applyGamePatch(for: profile))
            XCTAssertThrowsError(try PatchService.removeGamePatch(for: profile))
            XCTAssertThrowsError(try PatchService.installD3D9DLL(for: profile))
            try ConfigService.applyGraphicsSettings(for: profile)
            XCTAssertFalse(FileManager.default.fileExists(atPath: folder.appendingPathComponent("d3d9.dll").path))
            XCTAssertFalse(FileManager.default.fileExists(atPath: folder.appendingPathComponent("WTF").path))
        }
        let env = MoPEnvironment(home: root, resources: root, game: folder)
        try env.prepareDisplay()
        let settings = try Data(contentsOf: env.config)
        XCTAssertTrue(String(decoding: settings, as: UTF8.self).contains("textureFilteringMode \"5\""))
        try env.prepareDisplay()
        XCTAssertEqual(try Data(contentsOf: env.config), settings)
    }

    func testSeparateProfileSurvivesReload() throws {
        var manager = VersionManager.makeDefault()
        var custom = try XCTUnwrap(VersionManager.profileTemplates["pandasilicon"])
        custom.id = UUID().uuidString
        custom.displayName = "PandaSilicon"
        custom.gamePath = root.appendingPathComponent(MoPEnvironment.client).path
        manager.versions[custom.id] = custom
        manager.currentVersionID = custom.id
        let store = VersionStore(supportDirectory: root)
        try store.save(manager: manager)
        let loaded = store.loadVersionManager().manager
        XCTAssertEqual(loaded.currentVersion?.gamePath, custom.gamePath)
        XCTAssertEqual(loaded.currentVersion?.isMoP, true)
        XCTAssertFalse(try XCTUnwrap(loaded.currentVersion).supportsDLLLoading)
        XCTAssertEqual(loaded.orderedVersions().map(\.id), [custom.id])
        XCTAssertEqual(loaded.currentVersion?.clientDescription, "Mists of Pandaria · 5.4.8")
    }
}

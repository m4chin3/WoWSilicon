import XCTest
@testable import WoWSiliconSwift

final class ForkSettingsTests: XCTestCase {
    private let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)

    override func setUpWithError() throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: root)
    }

    private var current: URL { root.appendingPathComponent("WoWSilicon") }
    private var fork: URL { root.appendingPathComponent("WoWSilicon-MoP") }

    private func write(_ text: String, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
    }

    private func read(_ url: URL) throws -> String { try String(contentsOf: url, encoding: .utf8) }

    private func settingsBackups() throws -> [URL] {
        let folder = current.appendingPathComponent("Backups")
        guard FileManager.default.fileExists(atPath: folder.path) else { return [] }
        return try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.hasPrefix("original-settings-") }
    }

    func testTurtleSiliconSettingsAreOfferedOnceAndNeverDiscarded() throws {
        let legacy = root.appendingPathComponent("TurtleSilicon")
        XCTAssertFalse(MigrationService.shouldOfferLegacyMigration(support: root))
        try write("turtle profiles", to: legacy.appendingPathComponent("versions.json"))
        try write("turtle prefs", to: legacy.appendingPathComponent("prefs.json"))
        try write("current prefs", to: current.appendingPathComponent("prefs.json"))
        XCTAssertTrue(MigrationService.shouldOfferLegacyMigration(support: root))

        try MigrationService.migrate(support: root)

        XCTAssertEqual(try read(current.appendingPathComponent("versions.json")), "turtle profiles")
        XCTAssertEqual(try read(current.appendingPathComponent("prefs.json")), "current prefs")
        XCTAssertEqual(try read(legacy.appendingPathComponent("prefs.json")), "turtle prefs")
        XCTAssertFalse(MigrationService.shouldOfferLegacyMigration(support: root))
    }

    func testForkSettingsReplaceOriginalAndMergeBackups() throws {
        try write("old profiles", to: current.appendingPathComponent("versions.json"))
        try write("old prefs", to: current.appendingPathComponent("prefs.json"))
        try write("macros", to: current.appendingPathComponent("Backups/macros/a.txt"))
        try write("mine", to: current.appendingPathComponent("Backups/shared/a.txt"))
        try write("fork profiles", to: fork.appendingPathComponent("versions.json"))
        try write("icon", to: fork.appendingPathComponent("Game.ico"))
        try write("shortcut", to: fork.appendingPathComponent("Shortcuts/one.json"))
        try write("theirs", to: fork.appendingPathComponent("Backups/shared/a.txt"))

        try MigrationService.prepareSettings(support: root)

        XCTAssertEqual(try read(current.appendingPathComponent("versions.json")), "fork profiles")
        XCTAssertEqual(try read(current.appendingPathComponent("prefs.json")), "old prefs")
        XCTAssertEqual(try read(current.appendingPathComponent("Game.ico")), "icon")
        XCTAssertEqual(try read(current.appendingPathComponent("Shortcuts/one.json")), "shortcut")
        XCTAssertEqual(try read(current.appendingPathComponent("Backups/macros/a.txt")), "macros")
        XCTAssertEqual(try read(current.appendingPathComponent("Backups/shared/a.txt")), "mine")
        let names = try FileManager.default.contentsOfDirectory(atPath: current.appendingPathComponent("Backups").path)
        let renamed = try XCTUnwrap(names.first { $0.hasPrefix("shared-") })
        XCTAssertEqual(try read(current.appendingPathComponent("Backups/\(renamed)/a.txt")), "theirs")
        let backup = try XCTUnwrap(settingsBackups().first)
        XCTAssertEqual(try read(backup.appendingPathComponent("versions.json")), "old profiles")
        XCTAssertEqual(try read(backup.appendingPathComponent("prefs.json")), "old prefs")
        XCTAssertFalse(FileManager.default.fileExists(atPath: fork.path))
    }

    func testForkSettingsMoveWithoutOriginal() throws {
        try write("fork profiles", to: fork.appendingPathComponent("versions.json"))
        try MigrationService.prepareSettings(support: root)
        XCTAssertEqual(try read(current.appendingPathComponent("versions.json")), "fork profiles")
        XCTAssertFalse(FileManager.default.fileExists(atPath: fork.path))
        XCTAssertEqual(try settingsBackups(), [])
    }

    func testOriginalProfilesAreBackedUpOnce() throws {
        var old = VersionManager(currentVersionID: "wrathsilicon", versions: VersionManager.defaultVersions)
        old.versions.removeValue(forKey: "pandasilicon")
        old.versions["wrathsilicon"]?.gamePath = "Custom/Path/Wow.exe"
        var legacy = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(old)) as? [String: Any])
        legacy.removeValue(forKey: "profileSchemaVersion")
        let saved = try JSONSerialization.data(withJSONObject: legacy)
        let source = current.appendingPathComponent("versions.json")
        try write("", to: source)
        try saved.write(to: source)

        let store = VersionStore(supportDirectory: root)
        for _ in 0..<2 {
            try MigrationService.prepareSettings(support: root)
            let loaded = store.loadVersionManager().manager
            XCTAssertEqual(loaded.currentVersion?.gamePath, "Custom/Path/Wow.exe")
            XCTAssertEqual(loaded.orderedVersions().map(\.id), ["wrathsilicon"])
        }
        let backups = try settingsBackups()
        XCTAssertEqual(backups.count, 1)
        XCTAssertEqual(try Data(contentsOf: XCTUnwrap(backups.first).appendingPathComponent("versions.json")), saved)
    }

    func testFreshInstallCreatesNothing() throws {
        try MigrationService.prepareSettings(support: root)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: root.path), [])
    }
}

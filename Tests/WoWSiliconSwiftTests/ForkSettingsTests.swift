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

    func testProfileImportDoesNotWriteThrough() throws {
        let stable = root.appendingPathComponent("WoWSilicon")
        try FileManager.default.createDirectory(at: stable, withIntermediateDirectories: true)
        var old = VersionManager(currentVersionID: "wrathsilicon", versions: VersionManager.defaultVersions)
        old.versions.removeValue(forKey: "pandasilicon")
        old.versions["wrathsilicon"]?.gamePath = "Custom/Path/Wow.exe"
        let saved = try JSONEncoder().encode(old)
        let source = stable.appendingPathComponent("versions.json")
        try saved.write(to: source)
        try MigrationService.importStableSettings(support: root)
        let store = VersionStore(supportDirectory: root)
        var imported = store.loadVersionManager().manager
        XCTAssertEqual(imported.currentVersion?.gamePath, "Custom/Path/Wow.exe")
        XCTAssertEqual(imported.orderedVersions().map(\.id), ["wrathsilicon"])
        imported.addProfile(name: "Mists", templateID: "pandasilicon")
        let selected = imported.currentVersionID
        try store.save(manager: imported)
        try MigrationService.importStableSettings(support: root)
        XCTAssertEqual(store.loadVersionManager().manager.currentVersionID, selected)
        XCTAssertEqual(try Data(contentsOf: source), saved)
    }
}

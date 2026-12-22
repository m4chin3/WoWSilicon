import XCTest
@testable import WoWSiliconSwift

final class ProfileManagementTests: XCTestCase {
    private func makeManager() throws -> VersionManager {
        var manager = VersionManager.makeDefault()
        var custom = try XCTUnwrap(manager.versions["pandasilicon"])
        custom.id = "custom"
        custom.displayName = "Custom"
        custom.gamePath = "/Games/Mists/Wow-64-rebuffed.exe"
        custom.settings.mopOptions.window = .medium
        manager.versions[custom.id] = custom
        manager.setCurrentVersion(id: custom.id)
        return manager
    }

    func testEditedProfilesSurviveRelaunchWithoutChangingSettings() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        var manager = try makeManager()
        var expected = try XCTUnwrap(manager.currentVersion)
        expected.displayName = "Mists"
        var rows = manager.profileRows
        rows.reverse()
        rows[0].name = "  Mists  "
        rows[1].name = "Another install"
        rows[2].hidden = true
        try manager.applyProfileRows(rows)
        try VersionStore(supportDirectory: root).save(manager: manager)
        let loaded = VersionStore(supportDirectory: root).loadVersionManager().manager
        XCTAssertEqual(loaded.currentVersion, expected)
        XCTAssertEqual(loaded.orderedVersions().map(\.id), rows.filter { !$0.hidden }.map(\.id))
        XCTAssertEqual(loaded.profileRows.map(\.id), rows.map(\.id))
        XCTAssertEqual(loaded.profileRows[1].name, "Another install")
        XCTAssertTrue(loaded.profileRows[2].hidden)
        XCTAssertNotNil(VersionManager.profileTemplates[rows[2].id])
    }

    func testHidingCurrentSelectsFirstVisibleAndRestoringDoesNotStealFocus() throws {
        var manager = try makeManager()
        manager.setCurrentVersion(id: "wrathsilicon")
        var rows = manager.profileRows
        for i in rows.indices { rows[i].hidden = rows[i].isDefault }
        try manager.applyProfileRows(rows)
        XCTAssertEqual(manager.currentVersionID, "custom")
        manager.setCurrentVersion(id: "wrathsilicon")
        XCTAssertEqual(manager.currentVersionID, "custom")
        XCTAssertEqual(manager.orderedVersions().count, 1)
        for i in rows.indices { rows[i].hidden = false }
        try manager.applyProfileRows(rows)
        XCTAssertEqual(manager.orderedVersions().count, rows.count)
        XCTAssertEqual(manager.currentVersionID, "custom")
    }

    func testRemovingLastCustomRestoresOneBuiltIn() throws {
        var manager = try makeManager()
        var rows = manager.profileRows
        rows.reverse()
        for i in rows.indices { rows[i].hidden = rows[i].isDefault }
        try manager.applyProfileRows(rows)
        manager.removeProfile(id: "custom")
        XCTAssertEqual(manager.orderedVersions().map(\.id), ["pandasilicon"])
        XCTAssertEqual(manager.currentVersionID, "pandasilicon")
        manager.removeProfile(id: "pandasilicon")
        XCTAssertNotNil(manager.currentVersion)
    }

    func testRejectsInvalidEditsWithoutPartialChanges() throws {
        var manager = try makeManager()
        let original = manager.profileRows
        var rows = original
        rows[0].name = "Updated"
        rows[1].name = "  \n"
        XCTAssertThrowsError(try manager.applyProfileRows(rows))
        rows[1].name = "Good"
        rows[rows.count - 1].hidden = true
        XCTAssertThrowsError(try manager.applyProfileRows(rows))
        rows.removeLast()
        XCTAssertThrowsError(try manager.applyProfileRows(rows))
        XCTAssertEqual(manager.profileRows, original)
        var defaults = VersionManager.makeDefault()
        var all = defaults.profileRows
        for i in all.indices { all[i].hidden = true }
        XCTAssertThrowsError(try defaults.applyProfileRows(all))
    }

    func testLegacyStoreAndObsoleteIDsHaveStableOrder() throws {
        let encoded = try JSONEncoder().encode(makeManager())
        var manager = try JSONDecoder().decode(VersionManager.self, from: encoded)
        XCTAssertNil(manager.profileOrder)
        manager.ensureDefaults()
        XCTAssertEqual(manager.orderedVersions().map(\.id), VersionManager.defaultOrder + ["custom"])
        manager.profileOrder = ["custom", "gone", "custom", "wrathsilicon"]
        manager.hiddenDefaultIDs = ["gone", "custom", "wrathsilicon"]
        manager.ensureDefaults()
        XCTAssertEqual(manager.orderedVersions().map(\.id), ["custom", "vanillasilicon", "burningsilicon", "pandasilicon"])
        XCTAssertEqual(manager.hiddenDefaultIDs, ["wrathsilicon"])
    }
}

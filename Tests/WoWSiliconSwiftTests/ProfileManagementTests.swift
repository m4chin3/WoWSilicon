import XCTest
@testable import WoWSiliconSwift

final class ProfileManagementTests: XCTestCase {
    private let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)

    override func tearDownWithError() throws {
        if FileManager.default.fileExists(atPath: root.path) {
            try FileManager.default.removeItem(at: root)
        }
    }

    func testTemplatesAreOnlyUsedForCreation() throws {
        var manager = VersionManager.makeDefault()
        XCTAssertNil(manager.currentVersion)
        XCTAssertTrue(manager.profileRows.isEmpty)
        XCTAssertEqual(VersionManager.templateOrder.count, 5)
        for id in VersionManager.templateOrder {
            let template = try XCTUnwrap(VersionManager.profileTemplates[id])
            manager.addProfile(name: "  New profile  ", templateID: id, wantsLauncher: true)
            let profile = try XCTUnwrap(manager.currentVersion)
            XCTAssertNotEqual(profile.id, template.id)
            XCTAssertEqual(profile.displayName, "New profile")
            XCTAssertEqual(profile.wantsLauncher, template.usesRosettaPatching)
            XCTAssertEqual(profile.settings, template.settings)
        }
        XCTAssertEqual(manager.orderedVersions().count, 5)
        XCTAssertTrue(Set(manager.versions.keys).isDisjoint(with: VersionManager.templateOrder))
    }

    func testEditedProfilesSurviveRelaunchWithoutChangingSettings() throws {
        var manager = VersionManager.makeDefault()
        manager.addProfile(name: "First", templateID: "wrathsilicon")
        manager.addProfile(name: "Custom", templateID: "pandasilicon")
        manager.updateCurrentVersion {
            $0.gamePath = "/Games/Mists/Wow-64-rebuffed.exe"
            $0.settings.mopOptions.window = .medium
        }
        var expected = try XCTUnwrap(manager.currentVersion)
        expected.displayName = "Mists"
        var rows = manager.profileRows
        rows.reverse()
        rows[0].name = "  Mists  "
        rows[1].name = "Another install"
        try manager.applyProfileRows(rows)
        let store = VersionStore(supportDirectory: root)
        try store.save(manager: manager)
        let loaded = store.loadVersionManager().manager
        XCTAssertEqual(loaded.currentVersion, expected)
        XCTAssertEqual(loaded.orderedVersions().map(\.id), rows.map(\.id))
        XCTAssertEqual(loaded.profileRows.last?.name, "Another install")
    }

    func testMigrationKeepsConfiguredProfilesAndNeverRestoresPlaceholders() throws {
        var old = VersionManager(currentVersionID: "wrathsilicon", versions: VersionManager.defaultVersions)
        old.versions["wrathsilicon"]?.gamePath = "/Games/Wrath/Wow.exe"
        old.versions["burningsilicon"]?.launcherExePath = "/Games/Launcher.exe"
        old.versions["pandasilicon"]?.settings.mopOptions.window = .medium
        old.profileOrder = ["gone", "pandasilicon", "vanillasilicon", "wrathsilicon", "wrathsilicon"]
        let file = root.appendingPathComponent("WoWSilicon-MoP/versions.json")
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoded = try JSONEncoder().encode(old)
        var legacy = try XCTUnwrap(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        legacy["hiddenDefaultIDs"] = ["burningsilicon"]
        try JSONSerialization.data(withJSONObject: legacy).write(to: file)

        let store = VersionStore(supportDirectory: root)
        var manager = store.loadVersionManager().manager
        XCTAssertEqual(manager.orderedVersions().map(\.id), ["pandasilicon", "wrathsilicon", "burningsilicon"])
        XCTAssertEqual(manager.currentVersion, old.currentVersion)
        manager.updateCurrentVersion { $0.gamePath = "" }
        try store.save(manager: manager)
        manager = store.loadVersionManager().manager
        XCTAssertEqual(manager.currentVersionID, "wrathsilicon")
        manager.removeProfile(id: "wrathsilicon")
        XCTAssertEqual(manager.currentVersionID, "pandasilicon")
        manager.removeProfile(id: "pandasilicon")
        manager.removeProfile(id: "burningsilicon")
        try store.save(manager: manager)
        XCTAssertNil(manager.currentVersion)
        XCTAssertTrue(store.loadVersionManager().manager.versions.isEmpty)
    }

    func testMigrationPreservesRenamesAndUnconfiguredCustomProfiles() {
        var manager = VersionManager(currentVersionID: "vanillasilicon", versions: VersionManager.defaultVersions)
        manager.versions["wrathsilicon"]?.displayName = "My Wrath"
        manager.versions["custom"] = VersionManager.defaultVersions["vanillasilicon"]
        manager.versions["custom"]?.id = "custom"
        manager.normalizeProfileList()
        XCTAssertEqual(manager.orderedVersions().map(\.id), ["wrathsilicon", "custom"])
        XCTAssertEqual(manager.currentVersion?.displayName, "My Wrath")
    }

    func testInvalidEditsAreAtomic() {
        var manager = VersionManager.makeDefault()
        manager.addProfile(name: "First", templateID: "wrathsilicon")
        manager.addProfile(name: "Second", templateID: "wrathsilicon")
        let original = manager.profileRows
        var rows = original
        rows[0].name = "Renamed"
        rows[1].name = " \n "
        XCTAssertThrowsError(try manager.applyProfileRows(rows))
        XCTAssertThrowsError(try manager.applyProfileRows([rows[0], rows[0]]))
        XCTAssertThrowsError(try manager.applyProfileRows([rows[0]]))
        XCTAssertEqual(manager.profileRows, original)
    }

    func testDuplicateUsesLatestSettingsAndSurvivesSourceRemoval() throws {
        var manager = VersionManager.makeDefault()
        manager.addProfile(name: "Mists", templateID: "pandasilicon")
        let original = try XCTUnwrap(manager.profileRows.first)
        let copy = original.duplicate(among: manager.profileRows)
        let second = original.duplicate(among: [original, copy])
        XCTAssertEqual(second.name, "Mists Copy 2")
        XCTAssertNotEqual(original.id, copy.id)
        manager.updateCurrentVersion {
            $0.gamePath = "/Games/Mists/Wow-64-rebuffed.exe"
            $0.settings.mopOptions.window = .medium
        }
        XCTAssertThrowsError(try manager.applyProfileRows([copy]))
        XCTAssertEqual(manager.currentVersionID, original.id)
        try manager.applyProfileRows([copy, second], removing: [original.id])
        XCTAssertEqual(manager.currentVersionID, copy.id)
        XCTAssertNil(manager.versions[original.id])
        XCTAssertEqual(manager.currentVersion?.gamePath, "/Games/Mists/Wow-64-rebuffed.exe")
        manager.updateCurrentVersion { $0.settings.mopOptions.window = .small }
        XCTAssertEqual(manager.versions[second.id]?.settings.mopOptions.window, .medium)
        try manager.applyProfileRows([], removing: [copy.id, second.id])
        XCTAssertNil(manager.currentVersion)
    }

    func testClientDescriptions() {
        let templates = VersionManager.profileTemplates
        XCTAssertEqual(templates["wrathsilicon"]?.clientDescription, "Wrath of the Lich King · 3.3.5a")
        XCTAssertEqual(templates["pandasilicon"]?.clientDescription, "Mists of Pandaria · 5.4.8")
        XCTAssertTrue(VersionManager.genericD3D9Template.clientDescription.contains("Direct3D 9"))
    }
}

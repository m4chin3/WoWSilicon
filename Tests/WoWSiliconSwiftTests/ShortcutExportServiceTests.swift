import XCTest
@testable import WoWSiliconSwift

final class ShortcutExportServiceTests: XCTestCase {
    func testWorkflowContainsSingleRunShellScriptAction() throws {
        let script = "printf 'hello'"
        let data = try ShortcutExportService.workflowData(
            name: "Launch Test Configuration",
            shellScript: script
        )
        let plist = try XCTUnwrap(
            PropertyListSerialization.propertyList(from: data, options: [], format: nil)
                as? [String: Any]
        )
        let actions = try XCTUnwrap(plist["WFWorkflowActions"] as? [[String: Any]])
        XCTAssertEqual(actions.count, 1)
        XCTAssertEqual(actions[0]["WFWorkflowActionIdentifier"] as? String, "is.workflow.actions.runshellscript")
        let parameters = try XCTUnwrap(actions[0]["WFWorkflowActionParameters"] as? [String: Any])
        XCTAssertEqual(parameters["WFShellScriptActionShell"] as? String, "/bin/zsh")
        XCTAssertEqual(parameters["WFShellScriptActionScript"] as? String, script)
        XCTAssertEqual(parameters["WFShellScriptActionInputMethod"] as? String, "Arguments")
        XCTAssertEqual(parameters["Shell"] as? String, "/bin/zsh")
        XCTAssertEqual(parameters["Script"] as? String, script)
    }

    func testPandaShortcutKeepsConfigurationLocalAndIndependent() throws {
        let support = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: support) }
        let id = UUID()
        var profile = try XCTUnwrap(VersionManager.profileTemplates["pandasilicon"])
        profile.gamePath = "/Games/Custom Mists/Wow-64-rebuffed.exe"
        profile.settings.environmentVariables = "EXAMPLE=local-only"
        profile.settings.mopOptions.window = .medium
        let snapshot = try MoPShortcut(version: profile)
        try snapshot.save(id: id, support: support)
        profile.settings.mopOptions.window = .small
        let loaded = try MoPShortcut.profile(id: id, support: support)
        XCTAssertTrue(loaded.isMoP)
        XCTAssertEqual(loaded.gamePath, profile.gamePath)
        XCTAssertEqual(loaded.settings.mopOptions.window, .medium)
        XCTAssertEqual(loaded.settings.environmentVariables, "EXAMPLE=local-only")
        let script = MoPShortcut.script(app: URL(fileURLWithPath: "/Apps/Player's Game.app"), id: id)
        XCTAssertTrue(script.contains("Player'\\''s Game.app"))
        XCTAssertTrue(script.contains(id.uuidString))
        XCTAssertFalse(script.contains("local-only"))
        XCTAssertFalse(script.contains(profile.gamePath))
        XCTAssertThrowsError(try MoPShortcut.profile(id: UUID(), support: support))
        XCTAssertThrowsError(try MoPShortcut(version: VersionManager.genericD3D9Template))
    }
}

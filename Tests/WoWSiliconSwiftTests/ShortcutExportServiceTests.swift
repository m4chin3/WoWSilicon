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

    func testShortcutKeepsEveryProfileLocalAndIndependent() throws {
        let support = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: support) }
        let templates = [
            try XCTUnwrap(VersionManager.profileTemplates["pandasilicon"]),
            try XCTUnwrap(VersionManager.defaultVersions["wrathsilicon"]),
            VersionManager.genericD3D9Template
        ]
        for template in templates {
            let id = UUID()
            var profile = template
            profile.gamePath = "/Games/Custom Folder/Game.exe"
            profile.settings.environmentVariables = "EXAMPLE=local-only"
            let saved = profile
            try LaunchShortcut(profile: profile).save(id: id, support: support)
            profile.settings.environmentVariables = ""

            XCTAssertEqual(try LaunchShortcut.profile(id: id, support: support), saved)
            let script = LaunchShortcut.script(app: URL(fileURLWithPath: "/Apps/Player's Game.app"), id: id)
            XCTAssertEqual(script, "/usr/bin/open -n -g '/Apps/Player'\\''s Game.app' --args --launch-shortcut \(id.uuidString)")
        }
        XCTAssertThrowsError(try LaunchShortcut.profile(id: UUID(), support: support))
    }

    func testReadsShortcutsFromEarlierBuilds() throws {
        let support = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: support) }
        let folder = support.appendingPathComponent("WoWSilicon/Shortcuts")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let id = UUID()
        try Data(#"{"gamePath": "/Games/Mists/Wow-64-rebuffed.exe", "settings": {"environmentVariables": "A=1"}}"#.utf8)
            .write(to: folder.appendingPathComponent(id.uuidString + ".json"))

        let profile = try LaunchShortcut.profile(id: id, support: support)

        XCTAssertTrue(profile.isMoP)
        XCTAssertEqual(profile.gamePath, "/Games/Mists/Wow-64-rebuffed.exe")
        XCTAssertEqual(profile.settings.environmentVariables, "A=1")
        XCTAssertEqual(try LaunchShortcut.id(in: ["app", "--mop-shortcut", id.uuidString]), id)
        XCTAssertEqual(try LaunchShortcut.id(in: ["app", "--launch-shortcut", id.uuidString]), id)
        XCTAssertNil(try LaunchShortcut.id(in: ["app"]))
        XCTAssertThrowsError(try LaunchShortcut.id(in: ["app", "--launch-shortcut"]))
    }
}

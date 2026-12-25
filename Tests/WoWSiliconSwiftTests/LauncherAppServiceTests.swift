import AppKit
import XCTest
@testable import WoWSiliconSwift

final class LauncherAppServiceTests: XCTestCase {
    func testLauncherIsASignedAppThatNeverReplacesOtherApps() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let launcher = root.appendingPathComponent("WotLK & Friends.app")
        let icon = NSImage(size: NSSize(width: 48, height: 48), flipped: false) { NSColor.red.setFill(); $0.fill(); return true }

        for _ in 0..<2 { // The second pass replaces the first launcher.
            let id = UUID()
            try LauncherAppService.build(app: URL(fileURLWithPath: "/Apps/WoWSilicon.app"), id: id, icon: icon, at: launcher)
            let bundle = launcher.appendingPathComponent("Contents")
            let script = try String(contentsOf: bundle.appendingPathComponent("MacOS/launch"), encoding: .utf8)
            XCTAssertTrue(script.contains("--launch-shortcut \(id.uuidString)"))
            XCTAssertTrue(FileManager.default.isExecutableFile(atPath: bundle.appendingPathComponent("MacOS/launch").path))
            let info = try XCTUnwrap(NSDictionary(contentsOf: bundle.appendingPathComponent("Info.plist")))
            XCTAssertEqual(info["CFBundleName"] as? String, "WotLK & Friends")
            XCTAssertNotNil(NSImage(contentsOf: bundle.appendingPathComponent("Resources/icon.icns")))
            let check = try ProcessRunner.run(executablePath: "/usr/bin/codesign", arguments: ["--verify", "--strict", launcher.path], timeout: 20)
            XCTAssertEqual(check.exitCode, 0, check.combinedOutput)
        }

        let other = root.appendingPathComponent("Other.app")
        try FileManager.default.createDirectory(at: other, withIntermediateDirectories: true)
        XCTAssertThrowsError(try LauncherAppService.build(app: launcher, id: UUID(), icon: nil, at: other))
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: other.path), [])
    }

    func testSuggestedNameIsAValidFileName() throws {
        var version = VersionManager.genericD3D9Template
        for (name, expected) in [("WotLK Warmane", "WotLK Warmane.app"), ("a/b:c", "a-b-c.app"), (" .", "WoW.app")] {
            version.displayName = name
            XCTAssertEqual(LauncherAppService.suggestedName(for: version), expected)
        }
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
            XCTAssertTrue(script.hasPrefix("#!/bin/sh\n/usr/bin/open -n -g '/Apps/Player'\\''s Game.app' --args --launch-shortcut \(id.uuidString) && exit\n"))
        }
        XCTAssertThrowsError(try LaunchShortcut.profile(id: UUID(), support: support))
    }

    func testLauncherFollowsItsProfileUntilItIsRemoved() throws {
        let support = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: support) }
        let store = VersionStore(supportDirectory: support)
        var manager = VersionManager.makeDefault()
        manager.addProfile(name: "Wrath", templateID: "wrathsilicon")
        let created = try XCTUnwrap(manager.currentVersion)
        let id = UUID()
        try LaunchShortcut(profile: created).save(id: id, support: support)

        manager.updateCurrentVersion {
            $0.gamePath = "/Games/Moved/Wow.exe"
            $0.settings.environmentVariables = "NEW=1"
        }
        let changed = try XCTUnwrap(manager.currentVersion)
        manager.addProfile(name: "Other", templateID: "pandasilicon")
        try store.save(manager: manager)
        XCTAssertEqual(try LaunchShortcut.profile(id: id, support: support), changed)

        try manager.applyProfileRows(manager.profileRows.filter { $0.id != created.id }, removing: [created.id])
        try store.save(manager: manager)
        XCTAssertEqual(try LaunchShortcut.profile(id: id, support: support), created)

        // An unreadable list is left alone.
        let list = support.appendingPathComponent("WoWSilicon/versions.json")
        try Data("broken".utf8).write(to: list)
        XCTAssertEqual(try LaunchShortcut.profile(id: id, support: support), created)
        XCTAssertEqual(try Data(contentsOf: list), Data("broken".utf8))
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

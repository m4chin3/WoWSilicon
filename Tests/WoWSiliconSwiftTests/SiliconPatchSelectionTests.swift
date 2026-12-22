import XCTest
@testable import WoWSiliconSwift

final class SiliconPatchSelectionTests: XCTestCase {
    private let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)

    override func setUpWithError() throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: root)
    }

    func testSkinLevelsOnlyStagedForRebuffedWrathAndNeverEnabledImplicitly() throws {
        var wrath = try XCTUnwrap(VersionManager.defaultVersions["wrathsilicon"])
        wrath.gamePath = root.path
        let mods = root.appendingPathComponent("mods")
        try FileManager.default.createDirectory(at: mods, withIntermediateDirectories: true)
        let target = mods.appendingPathComponent(SiliconPatchSelection.skinLevels)
        try SiliconPatchSelection.stageWrathFixes(for: wrath, in: root)
        XCTAssertFalse(FileManager.default.fileExists(atPath: target.path))
        try Data().write(to: root.appendingPathComponent("rebuffed.dll"))
        try SiliconPatchSelection.stageWrathFixes(for: wrath, in: root)
        XCTAssertEqual(try Data(contentsOf: target).count, 419328)
        XCTAssertTrue(SiliconPatchSelection.usesStock(wrath))
        let userFile = Data([1,2,3])
        try userFile.write(to: target)
        try SiliconPatchSelection.stageWrathFixes(for: wrath, in: root)
        XCTAssertEqual(try Data(contentsOf: target), userFile)
    }

    func testWrathRepairKeepsVariantAndExplicitOptOut() throws {
        var wrath = try XCTUnwrap(VersionManager.defaultVersions["wrathsilicon"])
        wrath.gamePath = root.path
        let dlls = root.appendingPathComponent("dlls.txt")
        for choice in [SiliconPatchSelection.skinLevels, SiliconPatchSelection.preview, "libSiliconPatch.dll", ""] {
            let path = choice.isEmpty ? "" : "mods/" + choice
            let input = ["# keep", path, "mods/winerosetta.dll", "mods/extra.dll"].joined(separator: "\r\n")
            try input.write(to: dlls, atomically: true, encoding: .utf8)
            try PatchService.updateDllsTxt(in: root, for: wrath)
            let output = try String(contentsOf: dlls, encoding: .utf8).components(separatedBy: .newlines)
            XCTAssertEqual(output.first, SiliconPatchSelection.loader)
            XCTAssertEqual(output.filter(SiliconPatchSelection.isPatch), choice.isEmpty ? [] : [path])
            XCTAssertTrue(output.contains("# keep") && output.contains("mods/extra.dll"))
        }
    }

    func testSwitchingVariantsNeverStacksThem() throws {
        var wrath = try XCTUnwrap(VersionManager.defaultVersions["wrathsilicon"])
        wrath.gamePath = root.path
        for name in ["libSiliconPatch.dll", SiliconPatchSelection.preview, SiliconPatchSelection.skinLevels] {
            let file = root.appendingPathComponent(name)
            try Data().write(to: file)
            _ = try ModService.installMod(from: file, version: wrath, supportsDLL: true)
            let selected = try ModService.scanMods(version: wrath, supportsDLL: true).filter { $0.enabled && !$0.required }
            XCTAssertEqual(selected.map(\.name), [name])
        }
    }
}

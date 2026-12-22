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

    func testRepatchingRestoresStockPatchAndKeepsOtherMods() throws {
        let runtime = root.appendingPathComponent("Wine/lib")
        try FileManager.default.createDirectory(at: runtime, withIntermediateDirectories: true)
        try Data().write(to: runtime.appendingPathComponent("mtld3d.conf"))
        let key = BundledWineRuntime.environmentOverride
        let previous = ProcessInfo.processInfo.environment[key]
        setenv(key, runtime.deletingLastPathComponent().path, 1)
        defer { if let previous { setenv(key, previous, 1) } else { unsetenv(key) } }
        for name in ["WoW.exe", "DivxDecoder.dll"] { try Data("client".utf8).write(to: root.appendingPathComponent(name)) }
        var wrath = try XCTUnwrap(VersionManager.defaultVersions["wrathsilicon"])
        wrath.gamePath = root.appendingPathComponent("WoW.exe").path
        wrath.supportsDLLLoading = false // Skips running Wine to patch DivxDecoder.dll.
        wrath.settings.enableLibSiliconPatch = true
        let list = root.appendingPathComponent("dlls.txt")
        let patched = "mods/winerosetta.dll\nmods/libSiliconPatch.dll\nmods/extra.dll\n"
        try "mods/extra.dll\n".write(to: list, atomically: true, encoding: .utf8)

        for _ in 0..<2 {
            try PatchService.applyGamePatch(for: wrath)
            XCTAssertEqual(try String(contentsOf: list, encoding: .utf8), patched)
            XCTAssertTrue(FileManager.default.fileExists(atPath: root.appendingPathComponent(SiliconPatchSelection.stock).path))
            try PatchService.removeGamePatch(for: wrath)
        }

        try PatchService.applyGamePatch(for: wrath)
        try "mods/winerosetta.dll\n".write(to: list, atomically: true, encoding: .utf8)
        try PatchService.applyGamePatch(for: wrath)
        XCTAssertEqual(try String(contentsOf: list, encoding: .utf8), "mods/winerosetta.dll\n")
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
        try FileManager.default.createDirectory(at: root.appendingPathComponent("mods"), withIntermediateDirectories: true)
        try Data().write(to: root.appendingPathComponent(SiliconPatchSelection.loader))
        for choice in [SiliconPatchSelection.skinLevels, SiliconPatchSelection.preview, "libSiliconPatch.dll", ""] {
            let path = choice.isEmpty ? "" : "mods/" + choice
            let input = ["# keep", path, "mods/winerosetta.dll", "mods/extra.dll"].joined(separator: "\r\n")
            try input.write(to: dlls, atomically: true, encoding: .utf8)
            try PatchService.updateDllsTxt(in: root, selecting: SiliconPatchSelection.selected(for: wrath))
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

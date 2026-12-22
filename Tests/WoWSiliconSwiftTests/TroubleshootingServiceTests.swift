import XCTest
@testable import WoWSiliconSwift

final class TroubleshootingServiceTests: XCTestCase {
    func testResetKeepsBackups() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? fm.removeItem(at: root) }
        XCTAssertThrowsError(try TroubleshootingService.resetApplicationSupport(base: root))
        let support = root.appendingPathComponent("WoWSilicon")
        let saved = support.appendingPathComponent("Backups/original-settings/versions.json")
        for file in [saved, support.appendingPathComponent("versions.json"), support.appendingPathComponent("Shortcuts/one.json")] {
            try fm.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data("x".utf8).write(to: file)
        }
        try TroubleshootingService.resetApplicationSupport(base: root)
        XCTAssertEqual(try fm.contentsOfDirectory(atPath: support.path), ["Backups"])
        XCTAssertTrue(fm.fileExists(atPath: saved.path))
        XCTAssertThrowsError(try TroubleshootingService.resetApplicationSupport(base: root))
    }

    func testPermissionChecksVerifyGameDirectoryWithoutLeavingProbeFile() throws {
        let gameDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("WoWSiliconPermissionTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: gameDirectory) }
        try FileManager.default.createDirectory(at: gameDirectory, withIntermediateDirectories: true)

        let wowURL = gameDirectory.appendingPathComponent("WoW.exe")
        let divxURL = gameDirectory.appendingPathComponent("DivxDecoder.dll")
        try Data("wow".utf8).write(to: wowURL)
        try Data("divx".utf8).write(to: divxURL)

        var version = try XCTUnwrap(VersionManager.defaultVersions["vanillasilicon"])
        version.gamePath = wowURL.path
        let checks = TroubleshootingService.checkPermissions(
            context: TroubleshootingContext(
                gamePath: wowURL.path,
                currentVersion: version,
                isGamePatched: false
            ),
            wineBottleURL: gameDirectory.appendingPathComponent("test-bottle", isDirectory: true)
        )

        XCTAssertEqual(checks.first(where: { $0.id == "game-folder-read" })?.state, .passed)
        XCTAssertEqual(checks.first(where: { $0.id == "game-folder-write" })?.state, .passed)
        XCTAssertEqual(checks.first(where: { $0.id == "game-executable" })?.state, .passed)
        XCTAssertEqual(checks.first(where: { $0.id == "divx-decoder" })?.state, .passed)
        XCTAssertFalse(try FileManager.default.contentsOfDirectory(atPath: gameDirectory.path)
            .contains(where: { $0.hasPrefix(".wowsilicon-access-check-") }))
    }

    func testPermissionChecksReportUnconfiguredGamePath() {
        let checks = TroubleshootingService.checkPermissions(
            context: TroubleshootingContext(
                gamePath: nil,
                currentVersion: nil,
                isGamePatched: false
            ),
            wineBottleURL: FileManager.default.temporaryDirectory
                .appendingPathComponent("missing-test-bottle", isDirectory: true)
        )

        XCTAssertEqual(checks.first?.id, "game-folder")
        XCTAssertEqual(checks.first?.state, .unavailable)
        XCTAssertEqual(checks.first?.status, "Not configured")
    }

    func testDebugLogReportsSelectedX87Translation() throws {
        var version = try XCTUnwrap(VersionManager.defaultVersions["wrathsilicon"])
        version.settings.x87Backend = .x87Sidecar

        let result = TroubleshootingService.generateDebugLog(
            context: TroubleshootingContext(
                gamePath: nil,
                currentVersion: version,
                isGamePatched: false
            ),
            hideMacUserName: true,
            includeLatestErrorLog: false,
            wineBottleURL: FileManager.default.temporaryDirectory
                .appendingPathComponent("missing-test-bottle", isDirectory: true)
        )

        XCTAssertTrue(result.full.contains("x87 Translation: x87sidecar (x87sidecar)"))
        XCTAssertTrue(result.full.contains("x87sidecar version: v1.7.0"))
    }

    func testDebugLogReadsGameDirectoryWhenGamePathIsExecutable() throws {
        let gameDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("WoWSiliconDebugLogTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: gameDirectory) }

        let errorsDirectory = gameDirectory.appendingPathComponent("Errors", isDirectory: true)
        let wtfDirectory = gameDirectory.appendingPathComponent("WTF", isDirectory: true)
        try FileManager.default.createDirectory(at: errorsDirectory, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: wtfDirectory, withIntermediateDirectories: true)

        let wowURL = gameDirectory.appendingPathComponent("WoW.exe")
        try Data("wow".utf8).write(to: wowURL)
        try Data("example.dll".utf8).write(to: gameDirectory.appendingPathComponent("dlls.txt"))
        try Data("SET gxApi metal".utf8).write(to: wtfDirectory.appendingPathComponent("Config.wtf"))
        try Data("Example crash".utf8).write(to: errorsDirectory.appendingPathComponent("Error.txt"))

        var version = try XCTUnwrap(VersionManager.defaultVersions["wrathsilicon"])
        version.gamePath = wowURL.path
        version.executableName = wowURL.lastPathComponent

        let result = TroubleshootingService.generateDebugLog(
            context: TroubleshootingContext(
                gamePath: wowURL.path,
                currentVersion: version,
                isGamePatched: false
            ),
            hideMacUserName: false,
            includeLatestErrorLog: true,
            permissionChecks: [],
            wineBottleURL: gameDirectory.appendingPathComponent("test-bottle", isDirectory: true)
        )

        XCTAssertTrue(result.full.contains("  WoW.exe"))
        XCTAssertTrue(result.full.contains("dlls.txt content:\nexample.dll"))
        XCTAssertTrue(result.full.contains("Config.wtf (WTF):\nSET gxApi metal"))
        XCTAssertTrue(result.full.contains("File: Error.txt"))
        XCTAssertTrue(result.full.contains("Example crash"))
        XCTAssertFalse(result.full.contains("Failed to list game directory"))
        XCTAssertFalse(result.full.contains("Could not read Errors directory"))
    }

    func testDebugLogHidesAccountNamesAndEnvironmentValues() throws {
        let gameDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("WoWSiliconDebugLogTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: gameDirectory) }
        let wtf = gameDirectory.appendingPathComponent("WTF", isDirectory: true)
        try FileManager.default.createDirectory(at: wtf, withIntermediateDirectories: true)
        try Data("SET locale \"enUS\"\r\nSET accountName \"SECRETUSER\"\r\nset accountList \"!SECRETUSER|\"\r\nSET realmName \"Example\"\r\n".utf8)
            .write(to: wtf.appendingPathComponent("Config.wtf"))
        let wowURL = gameDirectory.appendingPathComponent("WoW.exe")
        try Data().write(to: wowURL)
        var version = try XCTUnwrap(VersionManager.defaultVersions["wrathsilicon"])
        version.gamePath = wowURL.path
        version.settings.environmentVariables = "API_TOKEN=hunter2;OTHER=value2"

        let result = TroubleshootingService.generateDebugLog(
            context: TroubleshootingContext(gamePath: wowURL.path, currentVersion: version, isGamePatched: false),
            hideMacUserName: false,
            includeLatestErrorLog: false,
            permissionChecks: [],
            wineBottleURL: gameDirectory.appendingPathComponent("test-bottle", isDirectory: true)
        )

        for log in [result.full, result.preview] {
            for secret in ["SECRETUSER", "hunter2", "value2"] { XCTAssertFalse(log.contains(secret), secret) }
            XCTAssertTrue(log.contains("SET accountName \"[REDACTED]\"\r\n"))
            XCTAssertTrue(log.contains("SET realmName \"Example\""))
            XCTAssertTrue(log.contains("API_TOKEN, OTHER (values hidden)"))
        }
    }

    func testDeleteDefaultWineBottleOnlyDeletesWineDirectory() throws {
        let home = FileManager.default.temporaryDirectory
            .appendingPathComponent("WoWSiliconTroubleshootingTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: home) }

        let wineBottle = home.appendingPathComponent(".wine", isDirectory: true)
        let unrelated = home.appendingPathComponent("keep-me", isDirectory: true)
        try FileManager.default.createDirectory(
            at: wineBottle.appendingPathComponent("drive_c", isDirectory: true),
            withIntermediateDirectories: true
        )
        try Data().write(to: wineBottle.appendingPathComponent("system.reg"))
        try FileManager.default.createDirectory(at: unrelated, withIntermediateDirectories: true)

        let deletedPath = try TroubleshootingService.deleteWineBottle(
            bottleURL: wineBottle,
            homeDirectory: home
        )

        XCTAssertEqual(deletedPath, wineBottle.path)
        XCTAssertFalse(FileManager.default.fileExists(atPath: wineBottle.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: unrelated.path))
    }

    func testDeleteDefaultWineBottleReportsWhenItDoesNotExist() throws {
        let home = FileManager.default.temporaryDirectory
            .appendingPathComponent("WoWSiliconTroubleshootingTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: home) }
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)

        let missingBottle = home.appendingPathComponent("WoWSilicon", isDirectory: true)
        XCTAssertThrowsError(try TroubleshootingService.deleteWineBottle(
            bottleURL: missingBottle,
            homeDirectory: home
        )) { error in
            guard case TroubleshootingServiceError.nothingToDelete = error else {
                return XCTFail("Expected nothingToDelete, got \(error)")
            }
        }
    }
}

import XCTest
@testable import WoWSiliconSwift

final class GameErrorLogTests: XCTestCase {
    func testFindsNewestLogOfThisSessionAndItsReason() throws {
        let game = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: game) }
        let start = Date(timeIntervalSince1970: 1_000_000)
        XCTAssertNil(GameErrorLog.latest(in: game, since: start))
        let errors = game.appendingPathComponent("Errors")
        try FileManager.default.createDirectory(at: errors, withIntermediateDirectories: true)
        func add(_ name: String, _ reason: String, after seconds: TimeInterval) throws {
            let url = errors.appendingPathComponent(name)
            try "World of WarCraft (build 12340)\r\n\r\nThis application has encountered a critical error:\r\n\r\n\(reason)\r\n\r\nProgram:\tWow.exe\r\n"
                .write(to: url, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.modificationDate: start.addingTimeInterval(seconds)], ofItemAtPath: url.path)
        }
        try add("old Error.txt", "Old.", after: -5)
        XCTAssertNil(GameErrorLog.latest(in: game, since: start))
        try add("a Error.txt", "Not enough memory.", after: 20)
        try add("b Error.txt", "Earlier.", after: 10)
        try add("c Error.dmp", "Dump.", after: 30)

        let log = try XCTUnwrap(GameErrorLog.latest(in: game, since: start))
        XCTAssertEqual(log.url.lastPathComponent, "a Error.txt")
        XCTAssertEqual(log.reason, "Not enough memory.")
        XCTAssertNil(GameErrorLog.reason(in: "Something else"))
        XCTAssertNil(GameErrorLog.reason(in: "This application has encountered a critical error:\n"))
    }

    func testWatchChecksOnlyAfterTheGameStops() throws {
        let game = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: game, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: game) }
        var version = try XCTUnwrap(VersionManager.defaultVersions["wrathsilicon"])
        version.gamePath = game.path
        var copy = version
        copy.displayName = "Copy"
        let start = Date(timeIntervalSince1970: 1_000_000)
        var watch = GameCrashWatch()

        // Profiles that share a folder are one session, named after the launched one.
        watch.start(copy, at: start)
        XCTAssertEqual(watch.update(running: [version, copy], at: start + 2), [])
        XCTAssertFalse(watch.isWaitingForLog)
        let ended = watch.update(running: [], at: start + 100)
        XCTAssertEqual(ended.map(\.profileName), ["Copy"])
        XCTAssertEqual(ended.first?.started, start)

        // Started elsewhere, then closed: checked for a few seconds only.
        XCTAssertEqual(watch.update(running: [version], at: start + 200), [])
        XCTAssertEqual(watch.update(running: [], at: start + 202).map(\.started), [start + 200])
        XCTAssertTrue(watch.isWaitingForLog)
        XCTAssertEqual(watch.update(running: [], at: start + 211).count, 1)
        XCTAssertFalse(watch.isWaitingForLog)
        XCTAssertEqual(watch.update(running: [], at: start + 213), [])

        watch.start(version, at: start + 300)
        watch.stop(folder: game)
        XCTAssertEqual(watch.update(running: [], at: start + 301), [])
    }
}

import XCTest
@testable import WoWSiliconSwift

final class GameLogTests: XCTestCase {
    private let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)

    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: root) }

    func testKeepsOnlyTheLatestLogsAndNothingElseIsRemoved() throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let others = ["wine-_aewsbk8.log", "launcher.lock", "Config-before-setup-\(UUID().uuidString).wtf", "wine-\(UUID().uuidString).txt"]
        for name in others { try Data().write(to: root.appendingPathComponent(name)) }
        var logs: [URL] = []
        for age in 0..<14 {
            let url = GameLog.newFile(in: root)
            try Data().write(to: url)
            try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSinceNow: Double(-60 * (age + 1)))], ofItemAtPath: url.path)
            logs.append(url)
        }
        let new = GameLog.newFile(in: root)
        let file = try GameLog.create(at: new, profileName: "Test")
        try file.write(contentsOf: Data("output\n".utf8))
        try file.close()

        let left = Set(try FileManager.default.contentsOfDirectory(atPath: root.path))
        XCTAssertEqual(left, Set(others + [new.lastPathComponent] + logs.prefix(GameLog.limit - 1).map(\.lastPathComponent)))
        let text = try String(contentsOf: new, encoding: .utf8)
        XCTAssertTrue(text.hasPrefix("Test, ") && text.hasSuffix("\noutput\n"), text)
        XCTAssertEqual(try FileManager.default.attributesOfItem(atPath: new.path)[.posixPermissions] as? Int, 0o600)
    }

    func testFindsCrashLinesButNotOrdinaryErrors() throws {
        XCTAssertNil(GameLog.crashReason(in: "002c:err:d3d:wined3d_swapchain_resize_buffers holding back\nExited with status 5\n"))
        XCTAssertEqual(GameLog.crashReason(in: "a\n0024:wine: Unhandled page fault on read access to 00000000 at address 00401000\r\n0024:err:x\n"),
                       "wine: Unhandled page fault on read access to 00000000 at address 00401000")
        XCTAssertNotNil(GameLog.crashReason(in: "rosetta error: unexpected state"))
        XCTAssertNil(GameLog.crashReason(at: root.appendingPathComponent("missing.log")))

        // Only the end counts, so an early problem in a long session is ignored.
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let url = root.appendingPathComponent("long.log")
        try Data(("wine: Unhandled exception\n" + String(repeating: "x\n", count: 40_000)).utf8).write(to: url)
        XCTAssertNil(GameLog.crashReason(at: url))
    }
}

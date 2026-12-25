import XCTest
@testable import WoWSiliconSwift

final class FPSLimitTests: XCTestCase {
    func testValuesMatchWhatTheGamesAccept() {
        XCTAssertEqual([-5, 0, 1, 7, 8, 73, 1000, 5000].map(FPSLimit.normalized), [0, 0, 8, 8, 8, 73, 1000, 1000])
        XCTAssertEqual([-1, 0, 7, 8, 1000, 1001].map(FPSLimit.isValid), [false, true, false, true, true, false])
    }

    func testArrowsMoveToMultiplesOfFive() {
        func steps(_ limit: Int?) -> [Int] { [true, false].map { FPSLimit.step(limit, up: $0, start: 200) } }
        XCTAssertEqual(steps(60), [65, 55])
        XCTAssertEqual(steps(144), [145, 140])
        XCTAssertEqual(steps(nil), [205, 195])
        XCTAssertEqual(steps(8), [10, 8])
        XCTAssertEqual(steps(1000), [1000, 995])
        XCTAssertEqual(steps(0), [200, 200])
    }

    func testMoPAppliesAnyValidLimit() {
        func overrides(_ limit: String) -> [String] {
            MoPOptions(selections: ["maxFPS": limit, "gxVSync": "2"]).overrides.map { "\($0.0)=\($0.1)" }
        }
        XCTAssertEqual(overrides("73"), ["maxFPS=73"])
        XCTAssertEqual(overrides("0"), ["maxFPS=0"])
        for bad in ["5", "1001", "-1", "60.5", "fast", ""] { XCTAssertEqual(overrides(bad), [], bad) }
        XCTAssertTrue(MoPOptions.pandaDefaults.overrides.contains { $0 == ("maxFPS", "100") })
    }
}

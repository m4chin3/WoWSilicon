import XCTest
@testable import WoWSiliconSwift

final class NewBuildCheckTests: XCTestCase {
    private func reply(_ tag: String, _ page: String) -> Data {
        Data(#"{"tag_name": "\#(tag)", "html_url": "\#(page)", "name": "Any"}"#.utf8)
    }

    func testReadsBuildAndPageFromTheForkOnly() throws {
        let page = "https://github.com/m4chin3/WoWSilicon/releases/tag/m4chin3-3.2.2-30202.6"
        let release = try NewBuildCheck.release(from: reply("m4chin3-3.2.2-30202.6", page))
        XCTAssertEqual(release.build, "30202.6")
        XCTAssertEqual(release.page.absoluteString, page)

        for data in [reply("Preview3.3.0", page), reply("m4chin3-3.2.2-beta", page), reply("", page), Data("{}".utf8),
                     reply("m4chin3-3.2.2-30202.6", "https://example.com/m4chin3/WoWSilicon/x"),
                     reply("m4chin3-3.2.2-30202.6", "file:///m4chin3/WoWSilicon/x")] {
            XCTAssertThrowsError(try NewBuildCheck.release(from: data))
        }
    }

    func testComparesBuildNumbersAsNumbers() {
        XCTAssertTrue(NewBuildCheck.isNewer("30202.10", than: "30202.9"))
        XCTAssertTrue(NewBuildCheck.isNewer("30300.1", than: "30202.10"))
        XCTAssertFalse(NewBuildCheck.isNewer("30202.8", than: "30202.8"))
        XCTAssertFalse(NewBuildCheck.isNewer("30202.6", than: "30202.8"))
    }
}

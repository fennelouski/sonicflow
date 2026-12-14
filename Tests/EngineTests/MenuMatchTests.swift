import XCTest
@testable import Engine

final class MenuMatchTests: XCTestCase {
    func testFoldsHyphensSpacesCaseAndEllipsis() {
        XCTAssertTrue(MenuMatch.loosely("plugin", "plug-in"))
        XCTAssertTrue(MenuMatch.loosely("multichannel plugin", "Multichannel Plug-In"))
        XCTAssertTrue(MenuMatch.loosely("Bounce Mix...", "Bounce Mix…"))
        XCTAssertFalse(MenuMatch.loosely("plugin", "plug-ins"))
        XCTAssertFalse(MenuMatch.loosely("", ""))
    }

    func testExactBeatsLoose() {
        let titles: [String?] = ["plug in", nil, "plugin"]
        XCTAssertEqual(MenuMatch.pick("plugin", in: titles), 2, "the exact title wins over an earlier loose one")
        XCTAssertEqual(MenuMatch.pick("plug-in", in: titles), 0)
        XCTAssertNil(MenuMatch.pick("no insert", in: titles))
        XCTAssertNil(MenuMatch.pick("plug*", in: titles), "wildcards are matched by the caller")
    }
}

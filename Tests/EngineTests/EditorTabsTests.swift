import XCTest
@testable import Engine

final class EditorTabsTests: XCTestCase {
    func testOpeningKeepsPlaceAndMakesRoomFromTheOldestSavedTab() {
        var t = EditorTabs(limit: 3)
        t.open("a"); t.open("b"); t.open("c")
        t.open("a")
        XCTAssertEqual(t.ids, ["a", "b", "c"], "an open tab keeps its place")
        t.open("d")
        XCTAssertEqual(t.ids, ["a", "c", "d"], "b was used longest ago")
        t.open("e", keep: ["c"])
        XCTAssertEqual(t.ids, ["c", "d", "e"], "a goes; c has unsaved changes")
        t.open("f", keep: ["c", "d", "e"])
        XCTAssertEqual(t.ids, ["c", "d", "e", "f"], "with every other tab unsaved, nothing closes")
    }

    func testClosingShowsTheNeighbour() {
        var t = EditorTabs()
        for id in ["a", "b", "c"] { t.open(id) }
        XCTAssertEqual(t.close("b"), "c")
        XCTAssertEqual(t.close("c"), "a")
        XCTAssertNil(t.close("missing"))
        XCTAssertNil(t.close("a"))
        XCTAssertTrue(t.ids.isEmpty)
    }

    func testPruneMoveAndCloseOthers() throws {
        var t = EditorTabs()
        for id in ["a", "b", "c", "d"] { t.open(id) }
        t.prune(existing: ["a", "c", "d"])
        XCTAssertEqual(t.ids, ["a", "c", "d"])
        t.move("d", before: "a")
        XCTAssertEqual(t.ids, ["d", "a", "c"])
        t.move("d", before: nil)
        XCTAssertEqual(t.ids, ["a", "c", "d"])
        let back = try JSONDecoder().decode(EditorTabs.self, from: JSONEncoder().encode(t))
        XCTAssertEqual(back, t)
        t.closeOthers(than: "c")
        XCTAssertEqual(t.ids, ["c"])
    }
}

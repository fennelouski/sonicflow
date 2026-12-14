import XCTest
@testable import Engine

final class GetStartedTests: XCTestCase {
    func testItemsTickFromFacts() {
        let none = GetStarted.items(GetStarted.Facts())
        XCTAssertEqual(none.map(\.id), ["run", "daw", "device", "command", "shortcut", "surface"])
        XCTAssertTrue(none.allSatisfy { !$0.done })
        let some = GetStarted.items(GetStarted.Facts(ranCommand: true, hasDevice: true))
        XCTAssertEqual(some.filter(\.done).map(\.id), ["run", "device"])
    }

    func testSetupDeckPrefersTheAppDefault() {
        var small = Deck(id: "a", name: "Arrange", rows: 3, columns: 4, app: "com.ableton.live")
        small.isAppDefault = true
        let big = Deck(id: "b", name: "Session", rows: 3, columns: 5, app: "com.ableton.live")
        let sub = Deck(id: "c", name: "Sub", rows: 4, columns: 8, app: "com.ableton.live", parentID: "a")
        let other = Deck(id: "d", name: "Tracking", rows: 4, columns: 8, app: "com.avid.ProTools")
        XCTAssertEqual(GetStarted.deck(forApp: "com.ableton.live", in: [big, sub, small, other])?.id, "a")
        XCTAssertEqual(GetStarted.deck(forApp: "com.ableton.live", in: [big, sub, other])?.id, "b", "else the biggest top-level deck")
        XCTAssertNil(GetStarted.deck(forApp: "com.apple.logic10", in: [big, other]))
        XCTAssertEqual(GetStarted.deck(forApp: "com.ableton.live", in: [big, sub, small], fitting: (rows: 3, columns: 5))?.id, "b", "a deck the Stream Deck's size first")
    }
}

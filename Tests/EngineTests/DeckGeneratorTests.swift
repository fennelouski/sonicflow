import XCTest
@testable import Engine

final class DeckGeneratorTests: XCTestCase {
    func entries(_ n: Int) -> [DeckGenerator.Entry] { (1...n).map { .init(commandID: "c\($0)", label: "C\($0)") } }

    func testOneDeckWhenTheyFit() {
        let decks = DeckGenerator.decks(id: "tag-sdk", name: "SDK", entries: entries(15), rows: 3, columns: 5, app: "com.avid.ProTools")
        XCTAssertEqual(decks.count, 1)
        XCTAssertEqual(decks[0].buttons.map(\.position), Array(0..<15))
        XCTAssertEqual(decks[0].app, "com.avid.ProTools")
        XCTAssertEqual(decks[0].buttons[0].stateRules.first?.key, "command.c1.running")
    }

    func testPagesWithMoreAndBack() {
        // 15 keys: page 1 holds 14 and More; page 2 holds 13, More and Back; page 3 the last 3 and Back.
        let decks = DeckGenerator.decks(id: "t", name: "Mixing", entries: entries(30), rows: 3, columns: 5)
        XCTAssertEqual(decks.map(\.id), ["t", "t-2", "t-3"])
        XCTAssertEqual(decks.map(\.name), ["Mixing", "Mixing 2 of 3", "Mixing 3 of 3"])
        XCTAssertEqual(decks.map(\.parentID), [nil, "t", "t-2"])
        XCTAssertEqual(decks[0].button(at: 14)?.subDeckID, "t-2")
        XCTAssertEqual(decks[1].button(at: 13)?.subDeckID, "t-3")
        XCTAssertEqual(decks[1].backPosition, 14)
        XCTAssertEqual(decks[2].buttons.compactMap(\.commandID), ["c28", "c29", "c30"])
        XCTAssertEqual(decks[2].backPosition, 3)
        let all = decks.flatMap(\.buttons).compactMap(\.commandID)
        XCTAssertEqual(all, (1...30).map { "c\($0)" }, "every command once, in order")
        XCTAssertEqual(Set(decks.flatMap(\.buttons).map(\.id)).count, decks.flatMap(\.buttons).count)
        // A last page that fills to its Back key.
        let exact = DeckGenerator.decks(id: "e", name: "E", entries: entries(28), rows: 3, columns: 5)
        XCTAssertEqual(exact.count, 2)
        XCTAssertEqual(exact[1].buttons.count, 14)
        XCTAssertEqual(exact[1].backPosition, 14)
    }

    func testIDsAndSharedApp() {
        XCTAssertEqual(DeckGenerator.id(forTag: "Pro Tools SDK", taken: []), "tag-pro-tools-sdk")
        XCTAssertEqual(DeckGenerator.id(forTag: "sdk", taken: ["tag-sdk"]), "tag-sdk-2")
        XCTAssertEqual(DeckGenerator.id(forTag: "!!", taken: []), "tag-deck")
        XCTAssertEqual(DeckGenerator.name(forTag: "sdk"), "SDK")
        XCTAssertEqual(DeckGenerator.name(forTag: "mixing"), "Mixing")
        XCTAssertEqual(DeckGenerator.sharedApp([Command(id: "a", name: "A", app: "x"), Command(id: "b", name: "B", app: "x")]), "x")
        XCTAssertNil(DeckGenerator.sharedApp([Command(id: "a", name: "A", app: "x"), Command(id: "b", name: "B")]))
    }
}

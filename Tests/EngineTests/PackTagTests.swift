import XCTest
@testable import Engine

final class PackTagTests: XCTestCase {
    func entry(_ id: String, _ tags: [String]?, description: String? = nil) -> PackIndex.Entry {
        PackIndex.Entry(id: id, name: id, version: "1.0.0", description: description, url: "\(id).sonicpack", sha256: String(repeating: "a", count: 64), tags: tags)
    }

    func testTagsCountAndFilter() {
        let index = PackIndex(packs: [entry("mix-tools", ["mixing", "stream-deck"]), entry("post-kit", ["post", "mixing"]), entry("plain", nil)])
        XCTAssertEqual(index.tags.map(\.tag), ["mixing", "post", "stream-deck"])
        XCTAssertEqual(index.tags.first?.count, 2)
        XCTAssertEqual(index.search("", tag: "mixing").map(\.id), ["mix-tools", "post-kit"])
        XCTAssertEqual(index.search("", tag: "MIXING").count, 2, "tag filters ignore case")
        XCTAssertEqual(index.search("kit", tag: "stream-deck").map(\.id), [], "the query searches within the tag")
        XCTAssertEqual(index.search("strea").map(\.id), ["mix-tools"], "a query matches the start of a tag")
    }

    func testTagProblems() {
        XCTAssertEqual(PackIndex.tagProblems(["mixing", "any-daw"]), [])
        XCTAssertEqual(PackIndex.tagProblems(nil), [])
        XCTAssertEqual(PackIndex.tagProblems(["Mixing Tools"]).count, 1)
        XCTAssertEqual(PackIndex.tagProblems(["a", "a"]), ["lists a tag twice."])
        XCTAssertEqual(PackIndex.tagProblems((1...9).map { "t\($0)" }), ["has 9 tags; use 8 at most."])
        let bad = PackIndex(packs: [entry("x", ["Bad Tag"])])
        XCTAssertTrue(bad.problems().contains { $0.hasPrefix("Pack 1 (x): the tag \"Bad Tag\"") })
    }
}

final class DeckFileTests: XCTestCase {
    func testHandWrittenKeysCanLeaveOutStateRulesAndIDs() throws {
        let json = #"{"schemaVersion":1,"id":"d","name":"D","rows":1,"columns":2,"buttons":[{"position":1,"label":"Save","commandID":"save"}]}"#
        let d = try JSONDecoder().decode(Deck.self, from: Data(json.utf8))
        XCTAssertEqual(d.buttons.first?.stateRules, [])
        XCTAssertFalse(d.buttons.first?.id.isEmpty ?? true)
        let again = try JSONDecoder().decode(Deck.self, from: JSONEncoder().encode(d))
        XCTAssertEqual(again, d, "what's written back reads the same")
    }
}

final class KeyClashTests: XCTestCase {
    func press(_ id: String, _ key: String, _ summary: String? = nil, app: String = "com.ableton.live") -> Command {
        Command(id: id, name: id, app: app, summary: summary, steps: [Step(action: "keys.press", ["key": .string(key)])])
    }

    func testSameKeySameAppIsFlagged() {
        let p = KeyClash.problems([press("a", "cmd+i"), press("b", "Cmd+I"), press("c", "cmd+j")])
        XCTAssertEqual(p.count, 1)
        XCTAssertTrue(p[0].hasPrefix("a, b all press"))
    }

    func testViewsNamedOrOtherAppsAreFine() {
        XCTAssertEqual(KeyClash.problems([press("a", "cmd+i", "In Arrangement View."), press("b", "cmd+i", "In Session View.")]), [])
        XCTAssertEqual(KeyClash.problems([press("a", "cmd+i"), press("b", "cmd+i", app: "com.apple.logic10")]), [])
    }
}

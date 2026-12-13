import XCTest
@testable import Engine

final class TreeSearchTests: XCTestCase {
    final class Node {
        let title: String
        var kids: [Node]
        init(_ title: String, _ kids: [Node] = []) { self.title = title; self.kids = kids }
    }

    // An Edit window with two track headers, each with a Mute button, and a Mute button outside both.
    let window = Node("Edit: Song", [
        Node("Mute"),
        Node("Bass - Audio Track ", [Node("Track name"), Node("Mute")]),
        Node("Vocal - Audio Track ", [Node("Track name"), Node("Inserts A-E", [Node("Insert selector A")]), Node("Mute")]),
    ])

    func search(_ title: String, inside: String? = nil) -> [Node] {
        TreeSearch.all(from: window, children: { $0.kids }, matches: { $0.title == title },
                       inside: inside.map { p in { Wildcard.matches(p, $0.title.trimmingCharacters(in: .whitespaces)) } })
    }

    func testWithinScopesTheSearchToOneContainer() {
        XCTAssertEqual(search("Mute").count, 3)
        let vocal = search("Mute", inside: "Vocal - * Track")
        XCTAssertEqual(vocal.count, 1)
        XCTAssertTrue(vocal[0] === window.kids[2].kids[2])
        XCTAssertEqual(search("Insert selector A", inside: "Vocal - * Track").count, 1, "reaches nested controls")
        XCTAssertTrue(search("Insert selector A", inside: "Bass - * Track").isEmpty)
        XCTAssertEqual(search("Mute", inside: "* - * Track").count, 2, "every track header, not the loose button")
    }

    func testTargetWithinIsDescribedAndSaved() throws {
        let t = Target(role: "button", label: "Mute", within: "Vocal - * Track")
        XCTAssertEqual(t.plainDescription, "the Mute button in Vocal - * Track")
        XCTAssertEqual(Target(json: t.toJSON()), t)
        XCTAssertEqual(StepDescriber.describe(Step(action: "ui.click", ["target": t.toJSON(), "modifiers": "cmd"])),
                       "Cmd-click button Mute in Vocal - * Track")
    }

    func testModifierNames() {
        XCTAssertEqual(KeyChord.modifiers(parsing: "shift+cmd"), [.shift, .cmd])
        XCTAssertEqual(KeyChord.modifiers(parsing: "⌘⌥"), [.cmd, .opt])
        XCTAssertEqual(KeyChord.modifiers(parsing: ""), [])
    }
}

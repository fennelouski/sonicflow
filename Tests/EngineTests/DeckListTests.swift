import XCTest
@testable import Engine

final class DeckListTests: XCTestCase {
    func deck(rows: Int = 2, columns: Int = 3, fixed: [DeckButton] = []) -> Deck {
        var d = Deck(id: "markers", name: "Markers", rows: rows, columns: columns, buttons: fixed)
        d.list = DeckList(stateKey: "pt.markers", commandID: "go-to-marker", icon: "sf:flag")
        return d
    }

    func testItemsFromStringsAndObjects() {
        let list = DeckList(stateKey: "k", commandID: "c")
        let items = list.items(in: ["k": .array(["Verse", .number(3), .null, "", .object(["name": "Bridge", "number": 7]),
                                                  .object(["title": "Out", "id": "m9"]), .object(["colour": "red"])])])
        XCTAssertEqual(items.map(\.title), ["Verse", "3", "Bridge", "Out"])
        XCTAssertEqual(items[0].inputs["item"], "Verse")
        XCTAssertEqual(items[0].inputs["itemIndex"], 1)
        XCTAssertEqual(items[1].inputs["item"], .number(3))
        XCTAssertEqual(items[2].inputs["number"], 7, "an object's fields are inputs too")
        XCTAssertEqual(items[2].inputs["item"], "Bridge")
        XCTAssertEqual(items[3].inputs["item"], "m9", "an object's id is the item")
        XCTAssertEqual(items[3].inputs["itemIndex"], 6, "its place in the whole list, as the app numbers it")
        XCTAssertTrue(list.items(in: ["k": "not a list"]).isEmpty)
    }

    func testFreeKeysFillAndOwnKeysStay() {
        let d = deck(fixed: [DeckButton(position: 0, label: "Add marker", commandID: "add-marker")])
        let shown = d.expanded(state: ["pt.markers": .array(["Intro", "Verse", "Chorus"])])
        XCTAssertEqual(shown.buttons.map(\.label), ["Add marker", "Intro", "Verse", "Chorus"])
        XCTAssertEqual(shown.button(at: 1)?.commandID, "go-to-marker")
        XCTAssertEqual(shown.button(at: 2)?.inputs?["item"], "Verse")
        XCTAssertEqual(shown.button(at: 1)?.icon, "sf:flag")
        XCTAssertNil(shown.button(at: 4))
        XCTAssertEqual(d.expanded(state: [:]).button(at: 1)?.label, "Nothing listed yet")
        XCTAssertNil(d.expanded(state: [:]).button(at: 1)?.commandID)
        let plain = Deck(id: "p", name: "Plain", buttons: [DeckButton(position: 0, label: "A")])
        XCTAssertEqual(plain.expanded(state: [:]), plain)
    }

    func testLongListsPageWithMoreAndWrap() {
        let d = deck(fixed: [DeckButton(position: 0, label: "Add marker", commandID: "add-marker")])  // 5 free keys: 4 items and More
        let names = (1...9).map { JSONValue.string("M\($0)") }
        var state: [String: JSONValue] = ["pt.markers": .array(names)]
        XCTAssertEqual(d.listPageCount(state: state), 3)
        var shown = d.expanded(state: state)
        XCTAssertEqual(shown.buttons.map(\.label), ["Add marker", "M1", "M2", "M3", "M4", "More 1/3"])
        XCTAssertEqual(shown.button(at: 5)?.pageStep, 1)
        XCTAssertNil(shown.button(at: 5)?.commandID)
        state[d.listPageKey] = .number(Double(d.listPage(after: 1, state: state)))
        shown = d.expanded(state: state)
        XCTAssertEqual(shown.buttons.map(\.label), ["Add marker", "M5", "M6", "M7", "M8", "More 2/3"])
        XCTAssertEqual(shown.button(at: 1)?.inputs?["itemIndex"], 5)
        state[d.listPageKey] = .number(Double(d.listPage(after: 1, state: state)))
        XCTAssertEqual(d.expanded(state: state).buttons.map(\.label), ["Add marker", "M9", "More 3/3"])
        XCTAssertEqual(d.listPage(after: 1, state: state), 0, "wraps round")
        state["pt.markers"] = .array(["Only"])
        XCTAssertEqual(d.expanded(state: state).buttons.map(\.label), ["Add marker", "Only"], "a page past the end shows the list from the start")
    }

    func testListInputsFillFromTheItem() {
        let list = DeckList(stateKey: "k", commandID: "c", inputs: ["track": "{{itemIndex}}", "say": "Go to {{itemTitle}}", "fixed": 3])
        let item = list.items(in: ["k": .array(["Bass", "Drums"])])[1]
        XCTAssertEqual(item.inputs["track"], 2, "a whole {{name}} keeps the number")
        XCTAssertEqual(item.inputs["say"], "Go to Drums")
        XCTAssertEqual(item.inputs["fixed"], 3)
    }

    func testTheSelectedItemsKeyLights() {
        var d = deck(rows: 1, columns: 3)
        d.list?.selectedKey = "live.selectedTrack"
        d.list?.selectedValue = "{{itemIndex0}}"
        let state: [String: JSONValue] = ["pt.markers": .array(["Drums", "Bass", "Vox"]), "live.selectedTrack": 1]
        let shown = d.expanded(state: state)
        XCTAssertEqual(shown.buttons.map { $0.resolved(with: state).color }, [nil, DeckList.selectedColor, nil])
        d.list?.selectedValue = nil
        d.list?.selectedKey = "pt.marker"
        let byName = d.expanded(state: ["pt.markers": .array(["Drums", "Bass", "Vox"]), "pt.marker": "Vox"])
        XCTAssertEqual(byName.button(at: 2)?.resolved(with: ["pt.marker": "Vox"]).textColor, DeckList.selectedTextColor, "by title unless told otherwise")
    }

    func testSubDeckKeepsItsBackKey() {
        var d = deck(rows: 1, columns: 3)
        d.parentID = "home"
        XCTAssertEqual(d.backPosition, 0)
        XCTAssertEqual(d.listPositions, [1, 2])
        let shown = d.expanded(state: ["pt.markers": .array(["A", "B"])])
        XCTAssertNil(shown.button(at: 0))
        XCTAssertEqual(shown.button(at: 1)?.label, "A")
    }

    func testProblems() {
        var d = deck(rows: 1, columns: 1)
        d.list = DeckList(stateKey: "bad key", commandID: "")
        let p = d.listProblems(commandExists: { _ in true })
        XCTAssertEqual(p.count, 3, "\(p)")
        XCTAssertTrue(p.contains("Markers has one free key for its list: clear some keys, or make the deck bigger."))
        XCTAssertTrue(deck().listProblems(commandExists: { $0 == "go-to-marker" }).isEmpty)
        XCTAssertEqual(deck().listProblems(commandExists: { _ in false }), ["Markers's list keys run go-to-marker, which isn't in the library."])
    }

    func testListSurvivesARoundTripAndOldDecksRead() throws {
        let d = deck()
        XCTAssertEqual(try JSONDecoder().decode(Deck.self, from: JSONEncoder().encode(d)).list, d.list)
        let old = try JSONDecoder().decode(Deck.self, from: Data(#"{"schemaVersion":1,"id":"x","name":"X","rows":1,"columns":2,"buttons":[{"position":0,"label":"A"}]}"#.utf8))
        XCTAssertNil(old.list)
        XCTAssertFalse(String(decoding: try JSONEncoder().encode(old), as: UTF8.self).contains("list"))
    }

    func testFieldsOfObjectItems() {
        let list = DeckList(stateKey: "protools.markers", commandID: "go")
        let state: [String: JSONValue] = ["protools.markers": .array([.object(["title": "Verse", "number": 1]), .object(["name": "Chorus", "number": 4, "time": "17|1|000"]), "Bridge"])]
        XCTAssertEqual(list.fields(in: state), ["number", "time"], "title fields are {{itemTitle}}; plain names have none")
        XCTAssertEqual(list.fields(in: [:]), [])
    }

    func testUnfilledInputs() {
        let select = Command(id: "sel", name: "Select track", inputs: [CommandInput(key: "track", type: .text, prompt: "Track name"),
                                                                       CommandInput(key: "add", type: .bool, prompt: "Add", defaultValue: false),
                                                                       CommandInput(key: "itemIndex", type: .number, prompt: "Place")], steps: [])
        var list = DeckList(stateKey: "protools.trackNames", commandID: "sel")
        XCTAssertEqual(list.unfilledInputs(select).map(\.key), ["track"], "a default or a row name fills the others")
        XCTAssertEqual(list.unfilledInputProblems(select, where: "Tracks").count, 1)
        list.inputs = ["track": "{{itemTitle}}"]
        XCTAssertEqual(list.unfilledInputs(select), [])
        XCTAssertEqual(DeckList(stateKey: "k", commandID: "sel#preset").unfilledInputs(select), [], "a preset's inputs aren't known here")
    }
}

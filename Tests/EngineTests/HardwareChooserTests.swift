import XCTest
@testable import Engine

final class HardwareChooserTests: XCTestCase {
    func testFitsOnOnePageWithCancelLast() {
        var c = HardwareChooser(prompt: "Mix", options: ["Main", "TV", "Inst"], keyCount: 6)
        XCTAssertEqual((0..<6).map { c.label(at: $0) }, ["Main", "TV", "Inst", nil, nil, "Cancel"])
        XCTAssertEqual(c.press(1), .chose("TV"))
        XCTAssertEqual(c.press(5), .cancelled)
        XCTAssertNil(c.press(4))
    }

    func testPagesWhenTheyDontFit() {
        let opts = (1...8).map { "Mix \($0)" }
        var c = HardwareChooser(prompt: "Which", options: opts, keyCount: 6)
        XCTAssertEqual(c.pageCount, 3)
        XCTAssertEqual((0..<6).map { c.label(at: $0) }, ["Mix 1", "Mix 2", "Mix 3", nil, "»", "Cancel"])
        XCTAssertNil(c.press(4))
        XCTAssertEqual((0..<6).map { c.label(at: $0) }, ["Mix 4", "Mix 5", "Mix 6", "«", "»", "Cancel"])
        XCTAssertNil(c.press(4))
        XCTAssertEqual((0..<6).map { c.label(at: $0) }, ["Mix 7", "Mix 8", nil, "«", nil, "Cancel"])
        XCTAssertEqual(c.press(1), .chose("Mix 8"))
        XCTAssertNil(c.press(3))
        XCTAssertEqual(c.page, 1)
    }

    func testExactFitNeedsNoPaging() {
        let c = HardwareChooser(prompt: "x", options: ["a", "b", "c", "d", "e"], keyCount: 6)
        XCTAssertEqual(c.pageCount, 1)
        XCTAssertEqual(c.label(at: 4), "e")
    }

    func choose(onStreamDeck: Bool) -> Command {
        Command(id: "C", name: "Pick", steps: [
            Step(action: "input.choose", ["prompt": "Which mix", "options": ["Main", "TV"], "saveAs": "mix", "onStreamDeck": .bool(onStreamDeck)]),
            Step(action: "test.record", ["value": "{{mix}}"]),
        ])
    }

    func testChooseStepAsksOnTheStreamDeckThenFallsBackToTheScreen() async {
        let host = TestHost()
        host.hardwareAnswer = "TV"
        let (engine, r, _) = makeEngine([choose(onStreamDeck: true)], host: host)
        _ = await engine.run(commandID: "C")
        XCTAssertEqual(r.all, ["TV"])
        XCTAssertTrue(host.prompted.isEmpty)

        let screen = TestHost()
        screen.answers["mix"] = "Main"
        let (e2, r2, _) = makeEngine([choose(onStreamDeck: true)], host: screen)
        _ = await e2.run(commandID: "C")
        XCTAssertEqual(r2.all, ["Main"], "no Stream Deck: asks on screen")
        XCTAssertEqual(screen.hardwareAsked, ["Which mix"])

        let off = TestHost()
        off.answers["mix"] = "Main"; off.hardwareAnswer = "TV"
        let (e3, r3, _) = makeEngine([choose(onStreamDeck: false)], host: off)
        _ = await e3.run(commandID: "C")
        XCTAssertEqual(r3.all, ["Main"])
        XCTAssertTrue(off.hardwareAsked.isEmpty)
    }

    func testChooseFromAStateList() async {
        let cmd = Command(id: "M", name: "Go to a marker", steps: [
            Step(action: "input.choose", ["prompt": "Which marker", "fromState": "protools.markers", "saveAs": "marker"]),
            Step(action: "test.record", ["value": "{{marker.number}} {{marker.itemTitle}} {{marker.itemIndex}}"]),
        ])
        let host = TestHost()
        host.answers["marker"] = "Chorus"
        let (engine, r, _) = makeEngine([cmd], host: host)
        engine.setState("protools.markers", .array([.object(["title": "Verse", "number": 1]), .object(["title": "Chorus", "number": 4]), .null]))
        _ = await engine.run(commandID: "M")
        XCTAssertEqual(r.all, ["4 Chorus 2"], "the chosen item's fields, as a list deck's row has them")

        let empty = TestHost()
        empty.answers["marker"] = "Chorus"
        let (e2, r2, _) = makeEngine([cmd], host: empty)
        let run = await e2.run(commandID: "M")
        XCTAssertEqual(r2.all, [])
        XCTAssertTrue(empty.prompted.isEmpty, "nothing to choose from: no question")
        XCTAssertEqual(run.status, .failed)
    }
}

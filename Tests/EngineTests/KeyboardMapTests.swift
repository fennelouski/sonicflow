import XCTest
@testable import Engine

final class KeyboardMapTests: XCTestCase {
    let pt = "com.avid.ProTools"

    func triggers() -> [Trigger] {
        [
            Trigger(id: "a", input: .hotkey(KeyChord("1", [.ctrl])), commandID: "INS1", scope: .window(bundleID: pt, titlePattern: "Edit: *")),
            Trigger(id: "b", input: .hotkey(KeyChord("2", [.ctrl])), commandID: "INS2", scope: .app(bundleID: pt)),
            Trigger(id: "c", input: .hotkey(KeyChord("period", [.ctrl, .opt])), commandID: "STOP"),
            Trigger(id: "d", input: .hotkey(KeyChord("1", [.ctrl])), commandID: "LOGIC", scope: .app(bundleID: "com.apple.logic10")),
            Trigger(id: "e", input: .hotkey(KeyChord("3", [.ctrl])), commandID: "OFF", enabled: false),
            Trigger(id: "f", input: .hotkey(KeyChord("f13")), commandID: "F13"),
            Trigger(id: "g", input: .osc(address: "/x"), commandID: "OSC"),
        ]
    }

    func testUsesPerModifierSetAndApp() {
        let ctrl = KeyboardMap.uses(triggers(), modifiers: [.ctrl], app: pt)
        XCTAssertEqual(ctrl["1"]?.map(\.id), ["a"], "Logic's Ctrl 1 isn't shown for Pro Tools")
        XCTAssertEqual(ctrl["2"]?.map(\.id), ["b"])
        XCTAssertNil(ctrl["3"], "turned-off triggers are left out")
        XCTAssertEqual(KeyboardMap.uses(triggers(), modifiers: [.ctrl], app: nil)["1"]?.map(\.id), ["a", "d"], "every app clashes on the map")
        XCTAssertEqual(KeyboardMap.uses(triggers(), modifiers: [.ctrl, .opt], app: pt)["."]?.map(\.id), ["c"], "period lands on the . key")
    }

    func testModifierSetsMostUsedFirstAndOffMapKeys() {
        XCTAssertEqual(KeyboardMap.modifierSets(triggers(), app: nil), [[.ctrl], [], [.ctrl, .opt]])
        XCTAssertEqual(KeyboardMap.name([.cmd, .ctrl]), "Ctrl Cmd")
        XCTAssertEqual(KeyboardMap.offMap(triggers(), app: nil).map(\.trigger.id), ["f"])
        XCTAssertEqual(KeyboardMap.label("num7"), "7")
        XCTAssertEqual(KeyboardMap.label("left"), "←")
    }
}

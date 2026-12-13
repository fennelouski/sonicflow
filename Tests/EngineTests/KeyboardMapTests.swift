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

    func testKeyStatusAndPackShortcuts() {
        let k = KeyChord("1", [.ctrl])
        let g = Trigger(id: "g", input: .hotkey(k), commandID: "A")
        let g2 = Trigger(id: "g2", input: .hotkey(k), commandID: "B")
        let ptApp = Trigger(id: "pro-tools-starter.shortcut.1", input: .hotkey(k), commandID: "C", scope: .app(bundleID: pt))
        let ptWin = Trigger(id: "w", input: .hotkey(k), commandID: "D", scope: .window(bundleID: pt, titlePattern: "Mix: *"))
        let logic = Trigger(id: "l", input: .hotkey(k), commandID: "E", scope: .app(bundleID: "com.apple.logic10"))
        XCTAssertEqual(KeyboardMap.status([]), .free)
        XCTAssertEqual(KeyboardMap.status([g]), .single)
        XCTAssertEqual(KeyboardMap.status([g, g2]), .clash)
        XCTAssertEqual(KeyboardMap.status([g, ptApp]), .overrides)
        XCTAssertEqual(KeyboardMap.status([ptApp, ptWin]), .overrides)
        XCTAssertEqual(KeyboardMap.status([ptApp, logic]), .perApp)
        XCTAssertEqual(KeyboardMap.status([ptWin, logic]), .perApp)
        XCTAssertEqual(KeyboardMap.pack(of: ptApp), "pro-tools-starter")
        XCTAssertNil(KeyboardMap.pack(of: g))
    }
}

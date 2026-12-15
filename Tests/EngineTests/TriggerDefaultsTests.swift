import XCTest
@testable import Engine

final class TriggerDefaultsTests: XCTestCase {
    let pt = "com.avid.ProTools"

    func testNewTriggerFollowsTheCommandsApp() {
        XCTAssertEqual(TriggerDefaults.scope(forCommandApp: pt), .app(bundleID: pt))
        XCTAssertEqual(TriggerDefaults.scope(forCommandApp: nil), .global)
        XCTAssertEqual(TriggerDefaults.scope(forCommandApp: " "), .global)
        XCTAssertTrue(TriggerDefaults.shouldFollow(.global, previousCommandApp: nil))
        XCTAssertTrue(TriggerDefaults.shouldFollow(.app(bundleID: pt), previousCommandApp: pt))
        XCTAssertFalse(TriggerDefaults.shouldFollow(.app(bundleID: "com.apple.logic10"), previousCommandApp: pt), "a Where the person chose stays")
        XCTAssertFalse(TriggerDefaults.shouldFollow(.window(bundleID: pt, titlePattern: "Mix: *"), previousCommandApp: pt))
    }

    func testAppChoicesByNameDAWsFirstEachOnce() {
        let list = AppChoices.list(current: "com.example.Thing", daws: ["Pro Tools", "Logic Pro"],
                                   running: [("com.apple.Safari", "Safari"), (pt, "Pro Tools"), ("com.apple.finder", "Finder")])
        XCTAssertEqual(list.map(\.bundleID), ["com.example.Thing", pt, "com.apple.logic10", "com.apple.finder", "com.apple.Safari"])
        XCTAssertEqual(list.map(\.name), ["Thing", "Pro Tools", "Logic Pro", "Finder", "Safari"])
        XCTAssertEqual(AppChoices.list(current: "", daws: [], running: []).count, 0)
    }

    func testKeyboardSearchFindsByCommandAndKey() {
        let triggers = [
            Trigger(id: "a", input: .hotkey(KeyChord("b", [.ctrl, .opt])), commandID: "BOUNCE"),
            Trigger(id: "b", input: .hotkey(KeyChord("2", [.ctrl])), commandID: "PRINT", scope: .app(bundleID: pt)),
            Trigger(id: "c", input: .hotkey(KeyChord("3", [.ctrl])), commandID: "OFF", enabled: false),
            Trigger(id: "d", input: .osc(address: "/bounce"), commandID: "BOUNCE"),
        ]
        let names = ["BOUNCE": "Bounce and file", "PRINT": "Print stems, then bounce", "OFF": "Bounce old"]
        let found = KeyboardMap.search(triggers, for: "bounce", app: nil) { names[$0] }
        XCTAssertEqual(found.map(\.trigger.id), ["a", "b"], "name starts with it first; OSC and turned-off left out")
        XCTAssertEqual(KeyboardMap.search(triggers, for: "print", app: "com.apple.logic10") { names[$0] }.count, 0, "only what works in that app")
        XCTAssertEqual(KeyboardMap.search(triggers, for: "  ", app: nil) { names[$0] }.count, 0)
    }
}

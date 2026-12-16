import XCTest
import Engine
@testable import Triggers

final class TypingGuardTests: XCTestCase {
    func testTypingKeys() {
        for k in ["m", "M", "5", "space", "left", "delete", "return", ",", "num3"] {
            XCTAssertTrue(TypingGuard.isTypingKey(KeyChord(k)), k)
        }
        XCTAssertTrue(TypingGuard.isTypingKey(KeyChord("m", [.shift])), "Shift+M types a capital")
        XCTAssertTrue(TypingGuard.isTypingKey(KeyChord("e", [.opt])), "Option+E types an accent")
        for k in ["f5", "escape", "pageup", "help", "clear"] {
            XCTAssertFalse(TypingGuard.isTypingKey(KeyChord(k)), k)
        }
        XCTAssertFalse(TypingGuard.isTypingKey(KeyChord("m", [.cmd])))
        XCTAssertFalse(TypingGuard.isTypingKey(KeyChord("m", [.ctrl, .shift])))
        XCTAssertFalse(TypingGuard.isTypingKey(KeyChord("1", [.fn])))
    }

    func testTextInputRoles() {
        XCTAssertTrue(TypingGuard.isTextInput(role: "AXTextField", subrole: nil))
        XCTAssertTrue(TypingGuard.isTextInput(role: "AXTextArea", subrole: nil))
        XCTAssertTrue(TypingGuard.isTextInput(role: "AXComboBox", subrole: nil))
        XCTAssertTrue(TypingGuard.isTextInput(role: "AXGroup", subrole: "AXSearchField"))
        XCTAssertTrue(TypingGuard.isTextInput(role: "AXGroup", subrole: nil, editableAncestor: true), "editable web content")
        XCTAssertFalse(TypingGuard.isTextInput(role: "AXButton", subrole: nil))
        XCTAssertFalse(TypingGuard.isTextInput(role: nil, subrole: nil))
    }

    func testRouterLetsSingleKeysTypeInTextFields() {
        final class Box: @unchecked Sendable { var fired: [String] = []; var typing = false }
        let box = Box()
        let m = Trigger(id: "M", input: .hotkey(KeyChord("m")), commandID: "marker")
        let f5 = Trigger(id: "F5", input: .hotkey(KeyChord("f5")), commandID: "f5")
        let cmdM = Trigger(id: "CM", input: .hotkey(KeyChord("m", [.cmd, .shift])), commandID: "cmd")
        let always = Trigger(id: "S", input: .hotkey(KeyChord("space")), commandID: "play", firesWhileTyping: true)
        let router = TriggerRouter { t, _ in box.fired.append(t.id) }
        router.debounce = 0
        router.triggers = [m, f5, cmdM, always]
        router.isTyping = { box.typing }

        XCTAssertTrue(router.handle(.key(KeyChord("m"))), "no text field: the shortcut runs and the key is swallowed")
        box.typing = true
        XCTAssertFalse(router.handle(.key(KeyChord("m"))), "in a text field, M types an M")
        XCTAssertTrue(router.handle(.key(KeyChord("f5"))))
        XCTAssertTrue(router.handle(.key(KeyChord("m", [.cmd, .shift]))))
        XCTAssertTrue(router.handle(.key(KeyChord("space"))), "a trigger set to fire while typing still runs")
        XCTAssertEqual(box.fired, ["M", "F5", "CM", "S"])
    }

    func testOptionIsLeftOutOfFilesUnlessSet() throws {
        let plain = Trigger(id: "a", input: .hotkey(KeyChord("m")), commandID: "x")
        let json = String(data: try JSONEncoder().encode(plain), encoding: .utf8)!
        XCTAssertFalse(json.contains("firesWhileTyping"))
        let old = try JSONDecoder().decode(Trigger.self, from: Data(json.utf8))
        XCTAssertNil(old.firesWhileTyping)
        let set = Trigger(id: "b", input: .hotkey(KeyChord("m")), commandID: "x", firesWhileTyping: true)
        XCTAssertEqual(try JSONDecoder().decode(Trigger.self, from: JSONEncoder().encode(set)).firesWhileTyping, true)
    }
}

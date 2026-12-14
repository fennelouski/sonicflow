import XCTest
@testable import Engine

final class VariableScopeTests: XCTestCase {
    func testPlaceholders() {
        XCTAssertEqual(VariableScope.placeholders(in: "{{a}} and {{ track.name }} {{dialSteps ?? 1}} {{}} {{x y}}"), ["a", "track"])
        XCTAssertEqual(VariableScope.placeholders(in: "{{take ?? 1}}", skipFallbacks: false), [])
        XCTAssertEqual(VariableScope.placeholders(in: "no braces {{open"), [])
    }

    func testUnknownNamesWithSuggestions() {
        var c = Command(id: "c", name: "New track", steps: [
            Step(action: "keys.type", ["text": "{{trackNme}}"]),
            Step(action: "ui.getValue", ["target": ["label": "Name"], "saveAs": "current"]),
            Step(action: "flow.forEach", ["items": ["a"], "steps": [["action": "keys.type", "text": "{{item}} {{index}} {{current}}"]]]),
            Step(action: "system.setVariable", ["name": "folder", "value": "~/Music"]),
            Step(action: "keys.type", ["text": "{{folder}}/{{room}}/{{surfaceText}}/{{take ?? 1}}/{{mixName}}/{{mixName}}"]),
        ])
        c.inputs = [CommandInput(key: "trackName", prompt: "Track name")]
        let u = VariableScope.unknown(in: c)
        XCTAssertEqual(u.map(\.name), ["trackNme", "mixName"], "each unknown name once per step; fallbacks, inputs, saveAs, For each, Set variable, built-ins and trigger variables are fine")
        XCTAssertEqual(u[0].step, 1)
        XCTAssertEqual(u[0].suggestion, "trackName")
        XCTAssertNil(u[1].suggestion)
        XCTAssertEqual(u[1].step, 6, "steps are numbered with nested ones in order")
        XCTAssertEqual(VariableScope.unknown(in: c, extra: ["mixName"]).map(\.name), ["trackNme"], "this Mac's own variables count")
        XCTAssertEqual(u[0].message, "step 1 uses {{trackNme}}, which nothing in the command sets. Did you mean trackName?")
    }

    func testScriptsAreLeftToScriptCheck() {
        var c = Command(id: "s", name: "S")
        c.kind = .script(source: "keys.type('{{nope}}')")
        XCTAssertTrue(VariableScope.unknown(in: c).isEmpty)
    }
}

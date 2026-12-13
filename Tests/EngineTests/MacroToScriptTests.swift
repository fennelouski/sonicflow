import XCTest
@testable import Engine

final class MacroToScriptTests: XCTestCase {
    func testCommonStepsReadWellAndOthersKeepEverySetting() {
        var slow = Step(action: "ui.setValue", ["value": "Mono"])
        slow.target = Target(role: "popUpButton", label: "Format", window: "New Tracks")
        slow.retries = 2
        var off = Step(action: "keys.press", ["key": "cmd+z"]); off.disabled = true
        var noted = Step(action: "wait.time", ["ms": 300]); noted.note = "Let the dialog open"
        var click = Step(action: "ui.click"); click.target = Target(role: "button", label: "Create", window: "New Tracks")
        let c = Command(id: "VOX", name: "New vocal track", app: "com.avid.ProTools",
                        inputs: [CommandInput(key: "trackName", prompt: "Name")],
                        steps: [
                            Step(action: "menu.click", ["path": ["Track", "New..."]]),
                            noted, slow, click,
                            Step(action: "keys.type", ["text": "{{trackName}}"]),
                            off,
                            Step(action: "flow.try", ["steps": [JSONValue.object(Step(action: "keys.press", ["key": "return"]).json)], "catch": [JSONValue.object(Step(action: "system.log", ["message": "{{error}}"]).json)]]),
                            Step(action: "flow.repeat", ["times": 3, "steps": [JSONValue.object(Step(action: "keys.press", ["key": "down"]).json)]]),
                            Step(action: "deck.show", ["deck": "Mixing"]),
                        ])
        let js = MacroToScript.convert(c)
        let expected = """
        // Converted from the macro "New vocal track". Each line runs one step, as before.
        // Inputs: input.trackName. {{name}} values in steps still work.

        await app("com.avid.ProTools").menu("Track", "New...").click();
        // Let the dialog open
        await wait(300);
        await action("ui.setValue", {"retries":2,"target":{"label":"Format","role":"popUpButton","window":"New Tracks"},"value":"Mono"});
        await app("com.avid.ProTools").window("New Tracks").button("Create").click();
        await keys.type("{{trackName}}");
        // Turned off: await action("keys.press", {"key":"cmd+z"});
        try {
          await keys.press("return");
        } catch (e) {
          vars.set("error", e.message); // for {{error}} below
          log("{{error}}");
        }
        for (let i = 0; i < 3; i++) {
          await keys.press("down");
        }
        await showDeck("Mixing");

        """
        XCTAssertEqual(js, expected)
    }

    func testLinesForOneStep() {
        XCTAssertEqual(MacroToScript.lines([Step(action: "menu.click", ["path": ["File", "Save"]])], app: "com.apple.logic10"),
                       "await app(\"com.apple.logic10\").menu(\"File\", \"Save\").click();")
    }
}

import XCTest
@testable import Engine

final class ScriptCheckTests: XCTestCase {
    let index = ScriptCompletionIndex(definitions: ScriptCompletionTests.definitions)
    let actions = Set(ActionCatalog.all.map(\.name))

    func problems(_ s: String, inputs: [String]? = ["trackName"]) -> [String] {
        ScriptCheck.check(s, index: index, actions: actions, inputs: inputs).map(\.description)
    }

    func testFindsUnknownMethodsActionsAndInputs() {
        let script = """
        await keys.pres("cmd+s");
        await app("com.avid.ProTools")
          .window("Edit: *").buton("Solo").click();
        await action("ui.clik", {});
        await keys.type(input.trackNme);
        """
        XCTAssertEqual(problems(script), [
            "script line 1: keys.pres isn't part of the script API. Did you mean press?",
            "script line 3: app…window.buton isn't part of the script API. Did you mean button?",
            "script line 4: action(\"ui.clik\") isn't a known action. See the actions reference.",
            "script line 5: input.trackNme isn't one of this command's inputs. Did you mean trackName?",
        ])
    }

    func testLeavesWorkingCodeStringsCommentsAndLocalsAlone() {
        let script = """
        // keys.pres in a comment
        const pt = app("com.avid.ProTools");
        await pt.whatever();                 /* app("x").nope() */
        await keys.press("menu.click.x");
        await app("x").menu("Track", "New...").click();
        const w = await app("x").window("New Tracks").wait({ timeoutMs: 3000 });
        log.warn(String(input.trackName).trim());
        sf.ui.proTools.selectedTrack.trackSelect();
        await action("ui.click", { target: { label: "OK" } });
        Math.max(1, 2); JSON.parse("{}");
        """
        XCTAssertEqual(problems(script), [])
    }

    func testInputsLeavePerMacVariablesAlone() {
        XCTAssertEqual(problems("keys.type(input.room + input.name);", inputs: ["trackName"]), [], "per-Mac variables are in input too")
        XCTAssertEqual(problems("keys.type(input.tracName);", inputs: nil), [], "unknown inputs aren't checked")
        XCTAssertEqual(problems("keys.type(input.TrackName);"), ["script line 1: input.TrackName isn't one of this command's inputs. Did you mean trackName?"])
    }
}

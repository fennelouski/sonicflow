import XCTest
@testable import Engine

final class ScriptCompletionTests: XCTestCase {
    static let definitions: String = {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../ScriptAPI/types/automation.d.ts")
        return (try? String(contentsOf: url, encoding: .utf8)) ?? ""
    }()
    let index = ScriptCompletionIndex(definitions: definitions)

    func names(_ text: String, inputs: [String] = []) -> [String] { index.complete(text, inputs: inputs).map(\.name) }

    func testGlobalsAndObjects() {
        XCTAssertFalse(Self.definitions.isEmpty)
        XCTAssertEqual(names("await sh"), ["shell", "showDeck"])
        XCTAssertEqual(names("await keys.p"), ["press"])
        XCTAssertEqual(names("clipboard."), ["get", "set"])
        XCTAssertEqual(names("log.w"), ["warn"])
        XCTAssertEqual(index.complete("await app").first?.insert, "app(")
        XCTAssertEqual(index.complete("await wa").first?.signature, "wait(ms: number): Promise<null>")
    }

    func testProToolsHelpers() {
        XCTAssertEqual(names("await proTools.forEachS"), ["forEachSelectedClip", "forEachSelectedTrack"])
        XCTAssertEqual(names("proTools.selec"), ["selection", "selectionInSamples", "selectedTrackNames", "selectTracks"])
        XCTAssertNotNil(index.complete("proTools.withC").first?.doc)
        XCTAssertEqual(names("proTools.selectionInSamples().st"), ["start"], "follows the return type")
    }

    func testChainsFollowReturnTypesAndExtends() {
        XCTAssertEqual(names(#"await app("com.avid.ProTools").me"#), ["menu"])
        XCTAssertEqual(names(#"await app("x").menu("Track", "New...")."#), ["click", "isEnabled", "isChecked"])
        XCTAssertTrue(names(#"await app("x").window("Edit: (1)").bu"#).contains("button"), "windows find controls")
        XCTAssertEqual(names(#"await app("x").window("a").button("Solo").cl"#), ["click"])
        XCTAssertEqual(names(#"(await app("x").window("a").wait()).fo"#), [], "a parenthesized await isn't followed")
        XCTAssertEqual(names(#"await app("x").window("it's (odd)").focus"#), ["focus"])
        XCTAssertEqual(index.complete(#"app("x").window("a").button("b").wait"#).first?.doc != nil, true)
    }

    func testInputsAndUnknowns() {
        XCTAssertEqual(names("input.tr", inputs: ["trackName", "format"]), ["trackName"])
        XCTAssertEqual(names("nothing.he"), [])
        XCTAssertEqual(names("await keys.press(\"a\").x"), [], "a string result has no members listed")
    }

    func testParseChain() {
        XCTAssertEqual(ScriptCompletionIndex.parseChain(#"x = app("a").window("b").bu"#).chain, ["app", "window"])
        XCTAssertEqual(ScriptCompletionIndex.parseChain(#"x = app("a").window("b").bu"#).partial, "bu")
        XCTAssertEqual(ScriptCompletionIndex.parseChain("keys.").chain, ["keys"])
    }
}

final class ScriptOptionCompletionTests: XCTestCase {
    let index = ScriptCompletionIndex(definitions: ScriptCompletionTests.definitions)

    func keys(_ text: String) -> [String]? { index.optionKeys(text)?.map(\.name) }

    func testOptionNamesInsideBraces() {
        XCTAssertEqual(keys(#"await app("x").button("OK").click({ "#), ["timeoutMs", "retries", "optional"])
        XCTAssertEqual(keys(#"await app("x").button("OK").click({ ti"#), ["timeoutMs"])
        // Ones already given are left out, and a value after ":" isn't a name.
        XCTAssertEqual(keys(#"await app("x").button("OK").click({ timeoutMs: 3000, "#), ["retries", "optional"])
        XCTAssertNil(keys(#"await app("x").button("OK").click({ timeoutMs: 30"#))
        // Inline object types and intersections: StepOptions plus find's own options.
        let find = keys(#"await app("x").popUp("Insert").find("EQ3", { "#) ?? []
        XCTAssertTrue(find.contains("timeoutMs") && find.contains("width") && find.contains("prefer"), "\(find)")
        // The second argument when the first isn't an object.
        XCTAssertEqual(keys(#"await mouse.click(10, 20, { re"#), ["relativeTo"])
        XCTAssertNil(keys("const o = { "))
        XCTAssertNil(keys(#"await app("x").button("{ "#))
    }

    func testHoverShowsSignatureAndDoc() {
        let h = index.hover("await keys.press")
        XCTAssertTrue(h?.hasPrefix("press(") == true, h ?? "nil")
        XCTAssertNil(index.hover("await nothingHere"))
    }
}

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

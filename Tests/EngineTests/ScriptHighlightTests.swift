import XCTest
@testable import Engine

final class ScriptHighlightTests: XCTestCase {
    func text(_ source: String, _ t: ScriptHighlight.Token) -> String {
        let u = Array(source.utf16)[t.location..<(t.location + t.length)]
        return String(utf16CodeUnits: Array(u), count: u.count)
    }

    func kinds(_ source: String, api: Set<String> = ["ui", "keys", "proTools"]) -> [String] {
        ScriptHighlight.tokens(source, api: api).map { "\($0.kind.rawValue):\(text(source, $0))" }
    }

    func testColoursKeywordsStringsNumbersAndAPI() {
        XCTAssertEqual(kinds(#"const n = 3; await keys.press("cmd+s"); // save"#),
                       ["keyword:const", "number:3", "keyword:await", "api:keys", #"string:"cmd+s""#, "comment:// save"])
        // A name after a dot is a member, not the API's root or a keyword.
        XCTAssertEqual(kinds("x.keys.default = proTools.ui"), ["api:proTools"])
        XCTAssertEqual(kinds("let s = 'it\\'s'; /* a\nb */ 0x1F"), ["keyword:let", "string:'it\\'s'", "comment:/* a\nb */", "number:0x1F"])
    }

    func testTemplatesAndUnclosedStrings() {
        XCTAssertEqual(kinds("`a ${b}\nc` + 1"), ["string:`a ${b}\nc`", "number:1"])
        // An unclosed quote stops at its line's end, so the rest of the script still colours.
        XCTAssertEqual(kinds("\"open\nawait"), ["string:\"open", "keyword:await"])
        XCTAssertEqual(kinds("// last line"), ["comment:// last line"])
    }

    func testOffsetsAreUTF16() {
        let s = "log(\"🎚️\"); return"
        let t = ScriptHighlight.tokens(s)
        XCTAssertEqual(t.map(\.kind), [.string, .keyword])
        XCTAssertEqual(text(s, t[1]), "return")
        XCTAssertEqual(t[1].location + t[1].length, (s as NSString).length)
    }

    func testSyntaxErrorLine() {
        XCTAssertEqual(ScriptHighlight.syntaxErrorLine("SyntaxError: Unexpected token ')' (line 4)"), 4)
        XCTAssertNil(ScriptHighlight.syntaxErrorLine("Script error"))
    }

    func step(_ index: String, _ status: StepRecord.Status, line: Int?, message: String? = nil) -> StepRecord {
        StepRecord(index: index, action: "keys.press", summary: "", status: status, durationMs: 0, attempts: 1,
                   matchedTarget: nil, message: message, suggestion: nil, screenshot: nil, line: line)
    }

    func testMarksPreferProblemsThenFailures() {
        let marks = ScriptHighlight.marks(
            problems: [.init(line: 2, message: "keys.pres isn't part of the script API.")],
            syntaxError: nil,
            steps: [step("1", .passed, line: 1), step("2", .passed, line: 2), step("3", .passed, line: 5),
                    step("4", .failed, line: 5, message: "No Save button"), step("5", .passed, line: 5),
                    step("6", .passed, line: nil)])
        XCTAssertEqual(marks[1], .passed)
        XCTAssertEqual(marks[2], .problem("keys.pres isn't part of the script API."))
        XCTAssertEqual(marks[5], .failed("No Save button"))
        XCTAssertEqual(marks.count, 3)
        XCTAssertTrue(marks[5]!.isTrouble && marks[5]!.fromRun)
        XCTAssertTrue(marks[2]!.isTrouble && !marks[2]!.fromRun)
        XCTAssertFalse(marks[1]!.isTrouble)
        XCTAssertEqual(ScriptHighlight.marks(problems: [], syntaxError: "Unexpected EOF (line 7)", steps: [])[7],
                       .problem("Unexpected EOF (line 7)"))
    }

    func testStepLineIsOptionalInSavedRuns() throws {
        let old = #"{"index":"1","action":"keys.press","summary":"","status":"passed","durationMs":0,"attempts":1}"#
        XCTAssertNil(try JSONDecoder().decode(StepRecord.self, from: Data(old.utf8)).line)
        let rec = step("1", .passed, line: 9)
        XCTAssertEqual(try JSONDecoder().decode(StepRecord.self, from: JSONEncoder().encode(rec)).line, 9)
    }

    func testAPINamesComeFromTheDefinitions() {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../ScriptAPI/types/automation.d.ts")
        let index = ScriptCompletionIndex(definitions: (try? String(contentsOf: url, encoding: .utf8)) ?? "")
        XCTAssertTrue(index.globalNames.isSuperset(of: ["keys", "proTools", "app", "log"]))
    }
}

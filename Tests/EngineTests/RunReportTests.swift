import XCTest
@testable import Engine

final class RunReportTests: XCTestCase {
    func testReportHasVersionsStepsAndFailureButNotTheCommandUnlessAsked() async {
        let c = Command(id: "C", name: "Print stems", app: "com.avid.ProTools",
                        steps: [Step(action: "wait.time", ["ms": 1]), Step(action: "nope.nothing")])
        let (engine, _, _) = makeEngine([c])
        let run = await engine.run(c)
        let text = RunReport.markdown(run, appVersion: "2024.10", macOS: "15.2", command: c)
        XCTAssertTrue(text.hasPrefix("## Print stems: failed\n"), text)
        XCTAssertTrue(text.contains("SonicFlow \(AppInfo.version) · macOS 15.2 · Pro Tools 2024.10"), text)
        XCTAssertTrue(text.contains("This step uses an action called nope.nothing"), text)
        XCTAssertTrue(text.contains("| 1 | "), text)
        XCTAssertFalse(text.contains("```json"))
        let full = RunReport.markdown(run, appVersion: nil, macOS: nil, command: c, includeCommand: true)
        XCTAssertTrue(full.contains("```json") && full.contains("nope.nothing"))
        XCTAssertEqual(RunReport.cell("a|b\nc"), "a\\|b c")
    }

    func testScriptHelpHasTheScriptAndStepLines() {
        let c = Command(id: "S", name: "Vocal track", app: "com.avid.ProTools", kind: .script(source: "await keys.press(\"cmd+s\");\nlog(\"saved\");\n"))
        let before = RunReport.scriptHelp(c, run: nil, appVersion: nil, macOS: "15.2")
        XCTAssertTrue(before.hasPrefix("## Vocal track: not run yet\n"), before)
        XCTAssertTrue(before.contains("```js\nawait keys.press(\"cmd+s\");\nlog(\"saved\");\n```"), before)
        var run = RunRecord.cancelled(c, "r")
        run.status = .passed
        run.steps = [StepRecord(index: "1", action: "keys.press", summary: "Press cmd+s", status: .passed, durationMs: 4, attempts: 1,
                                matchedTarget: nil, message: nil, suggestion: nil, screenshot: nil, line: 1)]
        run.messages = ["saved"]
        run.messageLines = [2]
        let after = RunReport.scriptHelp(c, run: run, appVersion: nil, macOS: nil)
        XCTAssertTrue(after.contains("| Step | Line | What | Result | Time |"), after)
        XCTAssertTrue(after.contains("| 1 | 1 | Press cmd+s | passed | 4 ms |"), after)
        XCTAssertTrue(after.contains("- saved (line 2)"), after)
        XCTAssertTrue(after.contains("```js") && !after.contains("```json"), after)
    }
}

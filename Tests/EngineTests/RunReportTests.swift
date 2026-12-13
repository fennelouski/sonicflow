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
}

import XCTest
@testable import Engine

final class VersionDiffTests: XCTestCase {
    func testDiffMarksAddedAndRemovedLines() {
        let d = VersionDiff.diff(old: ["a", "b", "c", "d"], new: ["a", "c", "x", "d"])
        XCTAssertEqual(d, [.init(.same, "a"), .init(.removed, "b"), .init(.same, "c"), .init(.added, "x"), .init(.same, "d")])
        XCTAssertEqual(VersionDiff.summary(d), "1 line added, 1 removed since this version")
        XCTAssertEqual(VersionDiff.summary(VersionDiff.diff(old: ["a"], new: ["a"])), "Same as now")
        XCTAssertEqual(VersionDiff.diff(old: [], new: ["a"]), [.init(.added, "a")])
    }

    func testScriptsCompareSourceAndMacrosCompareSteps() {
        let s = Command(id: "s", name: "S", kind: .script(source: "await keys.press(\"cmd+s\");\nlog(\"x\");\n"))
        XCTAssertEqual(VersionDiff.lines(s), ["await keys.press(\"cmd+s\");", "log(\"x\");"])
        let m = Command(id: "m", name: "M", steps: [Step(action: "wait.time", ["ms": 500]), Step(action: "keys.press", ["keys": "cmd+s"])])
        let lines = VersionDiff.lines(m)
        XCTAssertEqual(lines.count, 2)
        XCTAssertEqual(lines[1], StepDescriber.describe(m.steps[1]))
    }
}

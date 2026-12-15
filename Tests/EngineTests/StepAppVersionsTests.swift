import XCTest
@testable import Engine
import Actions

/// Steps marked for an app version range, such as Logic Pro's Smart Controls key moving from B to Y in 13.
final class StepAppVersionsTests: XCTestCase {
    let logic = "com.apple.logic10"

    func engine(version: String?) -> (Engine, Recorder) {
        let host = TestHost()
        if let version { host.versions[logic] = version }
        var c = Command(id: "SC", name: "Show Smart Controls", steps: [
            Step(action: "keys.press", ["key": "b", "appVersions": "<13"]),
            Step(action: "keys.press", ["key": "y", "appVersions": ">=13"]),
        ])
        c.app = logic
        let (e, r, _) = makeEngine([c], host: host) { reg, rec in
            reg.register("keys.press") { step, _ in rec.add(step["key"]?.stringValue ?? ""); return .bool(true) }
        }
        return (e, r)
    }

    func testRunsOnlyTheStepForThisVersion() async {
        let (old, r12) = engine(version: "12.3")
        let run12 = await old.run(commandID: "SC")
        XCTAssertEqual(run12.status, .passed)
        XCTAssertEqual(r12.all, ["b"])
        XCTAssertEqual(run12.steps.map(\.status), [.passed, .skipped])
        XCTAssertTrue(run12.steps[1].message?.contains("Logic Pro >=13; this Mac has 12.3") == true, "\(run12.steps[1].message ?? "")")

        let (new, r13) = engine(version: "13.0.1")
        let run13 = await new.run(commandID: "SC")
        XCTAssertEqual(r13.all, ["y"])
        XCTAssertEqual(run13.steps.map(\.status), [.skipped, .passed])
    }

    func testUnknownVersionStopsWithAPlainMessage() async {
        let (e, r) = engine(version: nil)
        let run = await e.run(commandID: "SC")
        XCTAssertEqual(run.status, .failed)
        XCTAssertTrue(r.all.isEmpty, "Nothing is pressed when the version can't be read")
        XCTAssertTrue(run.steps.first?.message?.contains("couldn't be read") == true, "\(run.steps)")
    }

    func testRoundTripsAndDescribes() throws {
        var s = Step(action: "keys.press", ["key": "y"])
        XCTAssertNil(s.appVersions)
        s.appVersions = ">=13"
        XCTAssertEqual(s.json["appVersions"]?.stringValue, ">=13")
        XCTAssertTrue(StepDescriber.describe(s).hasSuffix("(only for version >=13)"), StepDescriber.describe(s))
        s.appVersions = ""
        XCTAssertNil(s.json["appVersions"], "An empty range is removed, not saved")
    }
}

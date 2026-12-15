import XCTest
@testable import Engine
import Actions

final class StepRepairTests: XCTestCase {
    let window: [Target] = [
        Target(role: "AXButton", label: "Create Track"),
        Target(role: "AXButton", label: "OK"),
        Target(role: "AXButton", label: "Cancel"),
        Target(role: "AXStaticText", label: "Create"),
        Target(role: "AXPopUpButton", label: "Track type", identifier: "trackType"),
        Target(role: "AXGroup"),
    ]

    func testClosestPutsTheSameRoleAndLettersFirst() {
        let near = StepRepair.closest(to: Target(role: "button", label: "Create"), among: window)
        XCTAssertEqual(near.first?.label, "Create Track")
        XCTAssertEqual(near.count, 2, "Cancel and OK share no letters in order with Create")
        XCTAssertTrue(near.contains { $0.role == "AXStaticText" })
    }

    func testClosestWorksEitherWayRoundAndByFirstWord() {
        XCTAssertEqual(StepRepair.closest(to: Target(role: "button", label: "Create Track..."), among: window).first?.label, "Create Track")
        let byWord = StepRepair.closest(to: Target(label: "Track Kind"), among: window)
        XCTAssertEqual(byWord.first?.label, "Track type")
    }

    func testClosestByIdentifierAndWildcardsIgnored() {
        XCTAssertEqual(StepRepair.closest(to: Target(identifier: "trackType"), among: window).first?.identifier, "trackType")
        XCTAssertEqual(StepRepair.closest(to: Target(role: "button", label: "Create*"), among: window).first?.label, "Create Track")
    }

    func testClosestByRoleAloneSkipsUnnamedControlsAndDuplicates() {
        let near = StepRepair.closest(to: Target(role: "popUpButton", path: [0, 3]), among: window + window)
        XCTAssertEqual(near.map(\.label), ["Track type"])
        XCTAssertTrue(StepRepair.closest(to: Target(role: "button", label: "Bounce"), among: window).isEmpty)
    }

    func testRetargetKeepsWindowWithinAndValue() {
        let wanted = Target(role: "button", label: "Create", path: [1, 2], window: "New Tracks", index: 1, within: "Panel", value: "On")
        let t = StepRepair.retarget(wanted, to: Target(role: "AXButton", label: "Create Track", identifier: "create"))
        XCTAssertEqual(t, Target(role: "button", label: "Create Track", window: "New Tracks", within: "Panel", value: "On"))
        let byID = StepRepair.retarget(Target(identifier: "old"), to: Target(role: "AXPopUpButton", label: "Kind", identifier: "new"))
        XCTAssertEqual(byID.identifier, "new")
        XCTAssertEqual(byID.role, "popUpButton")
    }

    func testApplyByNumberSkipsDisabledSteps() {
        let wanted = Target(role: "button", label: "Create")
        var off = Step(action: "ui.click", ["target": wanted.toJSON()]); off.disabled = true
        let c = Command(id: "C", name: "x", steps: [off, Step(action: "ui.click", ["target": wanted.toJSON()])])
        let fixed = StepRepair.apply(Target(role: "button", label: "Create Track"), replacing: wanted, at: "1", in: c)
        XCTAssertEqual(fixed?.steps[0].target, wanted, "the disabled step isn't step 1")
        XCTAssertEqual(fixed?.steps[1].target?.label, "Create Track")
    }

    func testApplyInsideAFlowStepNeedsAUniqueTarget() {
        let wanted = Target(role: "button", label: "Create")
        let click = Step(action: "ui.click", ["target": wanted.toJSON()])
        let iff = Step(action: "flow.if", ["condition": true, "then": .array([.object(click.json)])])
        let c = Command(id: "C", name: "x", steps: [Step(action: "test.record"), iff])
        let fixed = StepRepair.apply(Target(role: "button", label: "OK"), replacing: wanted, at: "2.1", in: c)
        XCTAssertEqual(fixed?.steps[1].nested("then").first?.target?.label, "OK")
        let twice = Command(id: "C", name: "x", steps: [iff, iff])
        XCTAssertNil(StepRepair.apply(Target(label: "OK"), replacing: wanted, at: "1.1", in: twice))
    }

    func testSentence() {
        XCTAssertEqual(StepRepair.sentence([Target(role: "AXButton", label: "Create Track"), Target(role: "AXButton", label: "OK")]),
                       "the Create Track button and the OK button")
    }

    func testAFailedRunCarriesTheClosestControls() async {
        let wanted = Target(role: "button", label: "Create", window: "New Tracks")
        let c = Command(id: "C", name: "New track", steps: [Step(action: "test.find", ["target": wanted.toJSON()])])
        let (engine, _, _) = makeEngine([c]) { reg, _ in
            reg.register("test.find") { step, ctx in
                ctx.nearbyControls = self.window
                throw AutomationError.elementNotFound(step.target!, window: "New Tracks", timeoutMs: 100)
            }
        }
        let run = await engine.run(commandID: "C")
        XCTAssertEqual(run.status, .failed)
        XCTAssertEqual(run.failure?.wanted, wanted)
        XCTAssertEqual(run.failure?.nearby?.first?.label, "Create Track")
        let report = RunReport.markdown(run, appVersion: nil, macOS: "15.0", command: c, includeCommand: false)
        XCTAssertTrue(report.contains("In the window instead: the Create Track button"), report)
        let again = try! JSONDecoder().decode(RunRecord.Failure.self, from: JSONEncoder().encode(run.failure!))
        XCTAssertEqual(again, run.failure)
        let old = try! JSONDecoder().decode(RunRecord.Failure.self, from: Data(#"{"stepIndex":"1","message":"m","suggestion":"s"}"#.utf8))
        XCTAssertNil(old.nearby)
    }
}

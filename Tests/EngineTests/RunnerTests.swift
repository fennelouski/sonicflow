import XCTest
@testable import Engine
import Actions

final class RunnerTests: XCTestCase {
    func rec(_ v: String, _ extra: [String: JSONValue] = [:]) -> Step {
        Step(action: "test.record", extra.merging(["value": .string(v)]) { a, _ in a })
    }

    func testRunsStepsInOrderAndRendersInputs() async {
        let c = Command(id: "C", name: "Order", inputs: [CommandInput(key: "mix", prompt: "Mix name")],
                        steps: [rec("a"), rec("{{mix}}"), rec("room {{room}}")])
        let host = TestHost()
        host.answers["mix"] = "Song v3"
        let (engine, r, _) = makeEngine([c], host: host)
        let run = await engine.run(commandID: "C")
        XCTAssertEqual(run.status, .passed)
        XCTAssertEqual(r.all, ["a", "Song v3", "room A"])
        XCTAssertEqual(run.steps.map(\.status), [.passed, .passed, .passed])
        XCTAssertEqual(host.prompted, ["mix"])
    }

    func testProvidedInputsSkipThePrompt() async {
        let c = Command(id: "C", name: "x", inputs: [CommandInput(key: "mix", prompt: "Mix")], steps: [rec("{{mix}}")])
        let (engine, r, host) = makeEngine([c])
        _ = await engine.run(commandID: "C", options: RunOptions(inputs: ["mix": "given"]))
        XCTAssertEqual(r.all, ["given"])
        XCTAssertTrue(host.prompted.isEmpty)
    }

    func testCancelledPromptCancelsRun() async {
        let c = Command(id: "C", name: "x", inputs: [CommandInput(key: "mix", prompt: "Mix")], steps: [rec("never")])
        let (engine, r, _) = makeEngine([c])
        let run = await engine.run(commandID: "C")
        XCTAssertEqual(run.status, .cancelled)
        XCTAssertTrue(r.all.isEmpty)
    }

    /// The failure from the Troubleshooting design: stopped at step 4 of 6, naming the control and window.
    func testFailureNamesStepControlAndFix() async throws {
        let c = try CommandFile.parse(FormatTests.prdExample, isScript: false)
        let host = TestHost()
        host.versions["com.avid.ProTools"] = "2024.10"
        host.answers["trackName"] = "Lead Vox"
        let (engine, r, _) = makeEngine([c], host: host) { reg, r in
            for a in ["menu.click", "wait.window", "ui.setValue", "keys.type", "keys.press"] {
                reg.register(a) { s, _ in r.add(s.action); return .null }
            }
            reg.register("ui.click") { s, ctx in
                throw AutomationError.elementNotFound(s.target!, window: "New Tracks", timeoutMs: ctx.timeoutMs)
            }
        }
        let run = await engine.run(commandID: c.id)
        XCTAssertEqual(run.status, .failed)
        XCTAssertEqual(run.headline, "Stopped at step 4 of 6")
        XCTAssertEqual(run.failure?.message, "It was looking for the Create button in the New Tracks window and didn't find it after 5 seconds.")
        XCTAssertEqual(run.steps.map(\.status), [.passed, .passed, .passed, .failed])
        XCTAssertEqual(r.all, ["menu.click", "wait.window", "ui.setValue"])
        XCTAssertNotNil(run.steps[3].suggestion)
    }

    func testStepFailMessageLeadsTheFailure() async throws {
        var click = Step(action: "ui.click", ["target": ["role": "AXButton", "label": "Solo"]])
        click.failMessage = "Select a track first"
        var block = Step(action: "flow.repeat", ["times": 1, "steps": [["action": "ui.click", "target": ["role": "AXButton", "label": "Mute"]]]])
        block.failMessage = "Open the Mix window first"
        let own = Command(id: "own", name: "Solo", steps: [click])
        let nested = Command(id: "nested", name: "Mute", steps: [block])
        let plain = Command(id: "plain", name: "Plain", steps: [Step(action: "ui.click", ["target": ["role": "AXButton", "label": "Solo"]])])
        let (engine, _, _) = makeEngine([own, nested, plain]) { reg, _ in
            reg.register("ui.click") { s, ctx in throw AutomationError.elementNotFound(s.target!, window: nil, timeoutMs: ctx.timeoutMs) }
        }
        let a = await engine.run(commandID: "own")
        XCTAssertEqual(a.failure?.message, "Select a track first")
        XCTAssertTrue(a.failure?.suggestion.contains("Solo") ?? false, "what went wrong follows: \(a.failure?.suggestion ?? "")")
        let b = await engine.run(commandID: "nested")
        XCTAssertEqual(b.failure?.message, "Open the Mix window first", "a block's message covers its steps")
        let c = await engine.run(commandID: "plain")
        XCTAssertNotEqual(c.failure?.message, "Select a track first")
        XCTAssertTrue(c.failure?.message.contains("Solo") ?? false)
        XCTAssertNil(Step(action: "ui.click", ["failMessage": "  "]).failMessage, "blank says nothing")
    }

    func testRunFromHereSkipsEarlierSteps() async {
        var off = rec("off"); off.disabled = true
        let loop = Step(action: "flow.repeat", ["times": 2, "steps": [["action": "test.record", "value": "in"]]])
        let c = Command(id: "C", name: "From", steps: [rec("a"), off, rec("b"), loop, rec("c")])
        let (engine, r, _) = makeEngine([c])
        let run = await engine.run(commandID: "C", options: RunOptions(startAtStep: 3))
        XCTAssertEqual(run.status, .passed)
        XCTAssertEqual(r.all, ["in", "in", "c"], "step 3 is the loop: the disabled step isn't counted, nested steps aren't skipped")
        XCTAssertEqual(run.steps.filter { $0.status == .skipped }.map(\.index), ["1", "2"])
        XCTAssertTrue(run.messages.contains { $0.contains("Started from step 3") })
        let whole = await engine.run(commandID: "C", options: RunOptions(startAtStep: 1))
        XCTAssertFalse(whole.steps.contains { $0.status == .skipped })
        let past = await engine.run(commandID: "C", options: RunOptions(startAtStep: 9))
        XCTAssertEqual(past.status, .failed)
        XCTAssertEqual(past.failure?.message, "This command has 4 steps, so it can't start at step 9.")
    }

    func testRequirementMismatchStopsBeforeAnyStep() async throws {
        let c = try CommandFile.parse(FormatTests.prdExample, isScript: false)
        let host = TestHost()
        host.versions["com.avid.ProTools"] = "2023.12"
        let (engine, _, _) = makeEngine([c], host: host)
        let run = await engine.run(commandID: c.id)
        XCTAssertEqual(run.status, .failed)
        XCTAssertEqual(run.failure?.message, "This command needs Pro Tools >=2024.3, and this Mac has 2023.12.")
        XCTAssertTrue(run.steps.isEmpty)
    }

    func testRetriesThenSucceeds() async {
        final class Counter: @unchecked Sendable { var n = 0 }
        let counter = Counter()
        let c = Command(id: "C", name: "x", steps: [Step(action: "test.flaky", ["retries": 2])])
        let (engine, _, _) = makeEngine([c]) { reg, _ in
            reg.register("test.flaky") { _, _ in
                counter.n += 1
                if counter.n < 3 { throw AutomationError.actionFailed("not yet") }
                return true
            }
        }
        let run = await engine.run(commandID: "C")
        XCTAssertEqual(run.status, .passed)
        XCTAssertEqual(run.steps[0].attempts, 3)
        XCTAssertEqual(run.headline, "Retried step 1 2 times")
    }

    func testOptionalStepIsSkipped() async {
        let c = Command(id: "C", name: "x", steps: [Step(action: "test.fail", ["optional": true]), rec("after")])
        let (engine, r, _) = makeEngine([c]) { reg, _ in reg.register("test.fail") { _, _ in throw AutomationError.actionFailed("boom") } }
        let run = await engine.run(commandID: "C")
        XCTAssertEqual(run.status, .passed)
        XCTAssertEqual(run.steps[0].status, .skipped)
        XCTAssertEqual(r.all, ["after"])
    }

    func testOnErrorContinue() async {
        let c = Command(id: "C", name: "x", steps: [Step(action: "test.fail"), rec("after")], onError: .continue)
        let (engine, r, _) = makeEngine([c]) { reg, _ in reg.register("test.fail") { _, _ in throw AutomationError.actionFailed("boom") } }
        let run = await engine.run(commandID: "C")
        XCTAssertEqual(run.status, .passedWithErrors)
        XCTAssertEqual(r.all, ["after"])
    }

    func testOnErrorRunsCleanupCommand() async {
        let cleanup = Command(id: "CLEAN", name: "Cleanup", steps: [rec("cleaned")])
        let c = Command(id: "C", name: "x", steps: [Step(action: "test.fail"), rec("never")], onError: .cleanup(commandID: "CLEAN"))
        let (engine, r, _) = makeEngine([c, cleanup]) { reg, _ in reg.register("test.fail") { _, _ in throw AutomationError.actionFailed("boom") } }
        let run = await engine.run(commandID: "C")
        XCTAssertEqual(run.status, .failed)
        XCTAssertEqual(r.all, ["cleaned"])
    }

    func testFlowIfRepeatForEach() async {
        let steps: [Step] = [
            Step(action: "system.setVariable", ["name": "mode", "value": "mix"]),
            Step(action: "flow.if", ["condition": ["var": "mode", "equals": "mix"],
                                     "then": [["action": "test.record", "value": "yes"]],
                                     "else": [["action": "test.record", "value": "no"]]]),
            Step(action: "flow.repeat", ["times": 2, "steps": [["action": "test.record", "value": "r{{iteration}}"]]]),
            Step(action: "flow.forEach", ["items": ["Kick", "Snare"], "as": "track", "steps": [["action": "test.record", "value": "{{track}}"]]]),
            Step(action: "flow.if", ["condition": ["not": ["var": "missing", "exists": true]], "then": [["action": "test.record", "value": "absent"]]]),
        ]
        let (engine, r, _) = makeEngine([Command(id: "C", name: "x", steps: steps)])
        let run = await engine.run(commandID: "C")
        XCTAssertEqual(run.status, .passed, run.failure?.message ?? "")
        XCTAssertEqual(r.all, ["yes", "r1", "r2", "Kick", "Snare", "absent"])
        XCTAssertTrue(run.steps.contains { $0.index == "3.2.1" })
    }

    func testFlowTryCatchAndStop() async {
        let steps: [Step] = [
            Step(action: "flow.try", ["steps": [["action": "test.fail"]], "catch": [["action": "test.record", "value": "caught: {{error}}"]]]),
            Step(action: "flow.stop", ["message": "done early"]),
            rec("never"),
        ]
        let (engine, r, _) = makeEngine([Command(id: "C", name: "x", steps: steps)]) { reg, _ in
            reg.register("test.fail") { _, _ in throw AutomationError.actionFailed("boom") }
        }
        let run = await engine.run(commandID: "C")
        XCTAssertEqual(run.status, .stopped)
        XCTAssertEqual(r.all, ["caught: boom"])
        XCTAssertEqual(run.messages, ["done early"])
    }

    func testVariablesComeBackOnlyWhenAsked() async {
        let (engine, _, _) = makeEngine([Command(id: "V", name: "v", steps: [
            Step(action: "system.calculate", ["expression": "2 + 3", "saveAs": "sum"]),
        ])])
        let plain = await engine.run(commandID: "V")
        XCTAssertNil(plain.variables, "not kept by default, so the run log never holds them")
        let asked = await engine.run(commandID: "V", options: RunOptions(returnVariables: true))
        XCTAssertEqual(asked.variables?["sum"], .number(5))
    }

    func testAFailureTryCaughtDoesntCountAgainstTheRun() async {
        let (engine, _, _) = makeEngine([Command(id: "T", name: "x", steps: [
            Step(action: "flow.try", ["steps": [["action": "test.fail"]], "catch": [["action": "test.record", "value": "fallback"]]]),
        ])]) { reg, _ in reg.register("test.fail") { _, _ in throw AutomationError.actionFailed("boom") } }
        let run = await engine.run(commandID: "T")
        XCTAssertEqual(run.status, .passed)
        let tried = run.steps.first { $0.index == "1.1" }
        XCTAssertEqual(tried?.status, .skipped)
        XCTAssertTrue(tried?.message?.hasPrefix("Failed, so Try ran its other steps") ?? false, tried?.message ?? "")
        // A failure in the other steps still counts.
        let (e2, _, _) = makeEngine([Command(id: "U", name: "y", steps: [
            Step(action: "flow.try", ["steps": [["action": "test.fail"]], "catch": [["action": "test.fail"]]]),
        ])]) { reg, _ in reg.register("test.fail") { _, _ in throw AutomationError.actionFailed("boom") } }
        let bad = await e2.run(commandID: "U")
        XCTAssertEqual(bad.status, .failed)
    }

    func testRunCommandPassesInputs() async {
        let child = Command(id: "CHILD", name: "Child", inputs: [CommandInput(key: "name", prompt: "Name")], steps: [rec("child {{name}}")])
        let parent = Command(id: "P", name: "Parent", steps: [Step(action: "flow.runCommand", ["command": "CHILD", "inputs": ["name": "Bass"]]), rec("back")])
        let (engine, r, _) = makeEngine([parent, child])
        let run = await engine.run(commandID: "P")
        XCTAssertEqual(run.status, .passed)
        XCTAssertEqual(r.all, ["child Bass", "back"])
    }

    func testRecursionIsCapped() async {
        let loop = Command(id: "L", name: "Loop", steps: [Step(action: "flow.runCommand", ["command": "L"])])
        let (engine, _, _) = makeEngine([loop])
        let run = await engine.run(commandID: "L")
        XCTAssertEqual(run.status, .failed)
        XCTAssertTrue(run.failure?.message.contains("10 levels") ?? false)
    }

    func testDryRunSkipsSideEffects() async throws {
        let dir = tempDir()
        let file = dir.appendingPathComponent("a.txt").path
        _ = FileManager.default.createFile(atPath: file, contents: Data())
        let c = Command(id: "C", name: "x", inputs: [CommandInput(key: "n", prompt: "N", defaultValue: "def")],
                        steps: [Step(action: "files.rename", ["path": .string(file), "to": "b.txt"]), Step(action: "files.exists", ["path": .string(file)])])
        let (engine, _, host) = makeEngine([c])
        let run = await engine.run(commandID: "C", options: RunOptions(dryRun: true))
        XCTAssertEqual(run.status, .passed)
        XCTAssertEqual(run.steps.map(\.status), [.dry, .dry])
        XCTAssertTrue(FileManager.default.fileExists(atPath: file), "dry run must not rename")
        XCTAssertTrue(host.prompted.isEmpty, "dry run uses defaults instead of prompting")
    }

    func testDryRunDoesNotFailStepsThatDependOnAPreviewedClick() async {
        let click = Step(action: "ui.click", ["target": ["label": "Bounce"]])
        let steps = [Step(action: "keys.press", ["key": "cmd+alt+b"]), Step(action: "wait.window", ["title": "Bounce Mix"]), click]
        let (engine, _, _) = makeEngine([Command(id: "C", name: "x", steps: steps),
                                         Command(id: "D", name: "y", steps: [click])]) { reg, _ in
            reg.register("wait.window") { s, _ in throw AutomationError.windowNotFound(s["title"]?.stringValue ?? "", timeoutMs: 10) }
            reg.register("ui.click") { s, _ in throw AutomationError.elementNotFound(Target(label: "Bounce"), window: nil, timeoutMs: 10) }
        }
        let run = await engine.run(commandID: "C", options: RunOptions(dryRun: true))
        XCTAssertEqual(run.status, .passed)
        XCTAssertEqual(run.steps.map(\.status), [.dry, .dry, .dry])
        XCTAssertEqual(run.steps[1].message, Engine.notCheckedMessage)
        XCTAssertTrue(run.steps[2].message?.hasPrefix("Not checked") ?? false)
        // With nothing previewed before it, a missing control is a real problem.
        let alone = await engine.run(commandID: "D", options: RunOptions(dryRun: true))
        XCTAssertEqual(alone.status, .failed)
    }

    func testConditionThatCantBeCheckedHere() async {
        let step = Step(action: "flow.if", ["condition": ["action": "menu.isChecked", "path": ["Options", "Click"]], "then": [["action": "test.record", "value": "then"]]])
        let (engine, _, _) = makeEngine([Command(id: "C", name: "x", steps: [step])])
        let dry = await engine.run(commandID: "C", options: RunOptions(dryRun: true))
        XCTAssertEqual(dry.status, .passed, "a dry run previews the true branch")
        let real = await engine.run(commandID: "C")
        XCTAssertEqual(real.status, .failed)
        XCTAssertFalse(real.failure?.message.contains("doesn't know") ?? true, real.failure?.message ?? "")
    }

    func testListValuesAreDescribed() {
        XCTAssertEqual(StepDescriber.describe(Step(action: "ui.setValue", ["target": ["label": "Bounce Source"], "value": ["bus", "Drums"]])),
                       "Set Bounce Source to bus > Drums")
        let field = JSONValue.object(["role": "textField", "window": "New Tracks", "index": 1])
        XCTAssertEqual(StepDescriber.describe(Step(action: "ui.setValue", ["target": field, "value": "Vox"])), "Set text field 2 in New Tracks to Vox")
        XCTAssertEqual(StepDescriber.describe(Step(action: "ui.click", ["target": field])), "Click text field 2 in New Tracks")
        let right = StepDescriber.describe(Step(action: "ui.rightClick", ["target": ["role": "button", "label": "Insert Assignment C"], "item": ["Freeze Up To This Insert"]]))
        XCTAssertTrue(right.hasSuffix("Insert Assignment C, then choose Freeze Up To This Insert"), right)
    }

    func testStepThroughCanSkipAndStop() async {
        let c = Command(id: "C", name: "x", steps: [rec("1"), rec("2"), rec("3")])
        let (engine, r, _) = makeEngine([c])
        let run = await engine.run(commandID: "C", options: RunOptions(stepGate: { s in s.index == "2" ? .skip : (s.index == "3" ? .stop : .run) }))
        XCTAssertEqual(r.all, ["1"])
        XCTAssertEqual(run.status, .stopped)
        XCTAssertEqual(run.steps.map(\.status), [.passed, .skipped])
    }

    func testTimeoutProducesPlainMessage() async {
        let c = Command(id: "C", name: "x", steps: [Step(action: "test.hang", ["timeoutMs": 100])])
        let (engine, _, _) = makeEngine([c]) { reg, _ in
            reg.register("test.hang") { _, _ in try await Task.sleep(nanoseconds: 10_000_000_000); return .null }
        }
        let start = Date()
        let run = await engine.run(commandID: "C")
        XCTAssertEqual(run.status, .failed)
        XCTAssertLessThan(Date().timeIntervalSince(start), 5)
        XCTAssertTrue(run.failure?.message.contains("didn't finish") ?? false, run.failure?.message ?? "")
    }

    func testWaitConditionPolls() async {
        let c = Command(id: "C", name: "x", steps: [
            Step(action: "test.later"),
            Step(action: "wait.condition", ["condition": ["action": "test.flag"], "timeoutMs": 2000]),
            rec("ok"),
        ])
        final class Flag: @unchecked Sendable { var on = false }
        let flag = Flag()
        let (engine, r, _) = makeEngine([c]) { reg, _ in
            reg.register("test.later") { _, _ in
                Task { try? await Task.sleep(nanoseconds: 200_000_000); flag.on = true }
                return .null
            }
            reg.register("test.flag") { _, _ in .bool(flag.on) }
        }
        let run = await engine.run(commandID: "C")
        XCTAssertEqual(run.status, .passed, run.failure?.message ?? "")
        XCTAssertEqual(r.all, ["ok"])
    }

    func testSameAppCommandsQueue() async {
        let a = Command(id: "A", name: "A", app: "com.avid.ProTools", steps: [Step(action: "test.slow", ["value": "A"])])
        let b = Command(id: "B", name: "B", app: "com.avid.ProTools", steps: [Step(action: "test.slow", ["value": "B"])])
        let (engine, r, _) = makeEngine([a, b]) { reg, r in
            reg.register("test.slow") { s, _ in
                r.add("start " + s["value"]!.stringValue!)
                try await Task.sleep(nanoseconds: 150_000_000)
                r.add("end " + s["value"]!.stringValue!)
                return .null
            }
        }
        async let ra = engine.run(commandID: "A")
        try? await Task.sleep(nanoseconds: 20_000_000)
        async let rb = engine.run(commandID: "B")
        _ = await (ra, rb)
        XCTAssertEqual(r.all, ["start A", "end A", "start B", "end B"])
    }

    func testPanicStopsRunningAndReleasesKeys() async {
        let c = Command(id: "C", name: "x", steps: [Step(action: "test.hang", ["timeoutMs": 30000]), rec("never")])
        let (engine, r, host) = makeEngine([c]) { reg, _ in
            reg.register("test.hang") { _, _ in try await Task.sleep(nanoseconds: 20_000_000_000); return .null }
        }
        let task = Task { await engine.run(commandID: "C") }
        try? await Task.sleep(nanoseconds: 100_000_000)
        engine.panic()
        let run = await task.value
        XCTAssertEqual(run.status, .cancelled)
        XCTAssertTrue(host.released)
        XCTAssertTrue(r.all.isEmpty)
    }

    func testCancelOneRun() async {
        let c = Command(id: "C", name: "x", steps: [Step(action: "test.hang", ["timeoutMs": 30000]), rec("never")])
        let (engine, r, host) = makeEngine([c]) { reg, _ in
            reg.register("test.hang") { _, _ in try await Task.sleep(nanoseconds: 20_000_000_000); return .null }
        }
        let task = Task { await engine.run(commandID: "C") }
        try? await Task.sleep(nanoseconds: 100_000_000)
        guard let id = engine.runningRecords.first?.id else { return XCTFail("not running") }
        engine.cancel(runID: id)
        let run = await task.value
        XCTAssertEqual(run.status, .cancelled)
        XCTAssertEqual(run.id, id)
        XCTAssertTrue(host.released)
        XCTAssertTrue(r.all.isEmpty)
    }

    func testUnknownCommandAndAction() async {
        let (engine, _, _) = makeEngine([Command(id: "C", name: "x", steps: [Step(action: "nope.nothing")])])
        let missing = await engine.run(commandID: "MISSING")
        XCTAssertEqual(missing.status, .failed)
        let run = await engine.run(commandID: "C")
        XCTAssertEqual(run.failure?.message, "This step uses an action called nope.nothing that this version doesn't know.")
    }

    func testFailedRunMarksItsKeysUntilTheNextRun() async {
        let bad = Command(id: "C", name: "x", steps: [Step(action: "nope.nothing")])
        let good = Command(id: "C", name: "x", steps: [Step(action: "wait.time", ["ms": 1])])
        let (engine, _, _) = makeEngine([bad])
        let key = DeckButton(position: 0, label: "Go", commandID: "C#loud", color: "#22252A",
                             stateRules: [StateRule(key: "command.C.lastStatus", equals: "failed", color: "#000000", label: "Again?")])
        _ = await engine.run(bad, options: RunOptions(dryRun: true))
        XCTAssertNil(engine.state["command.C.failed"], "a dry run doesn't mark keys")
        _ = await engine.run(bad)
        let red = key.resolved(with: engine.state)
        XCTAssertEqual(red.color, DeckButton.failedColor, "failure shows over the key's own rules, presets included")
        XCTAssertEqual(red.textColor, DeckButton.failedTextColor)
        XCTAssertEqual(red.label, "Again?", "the rule's label still applies")
        _ = await engine.run(good)
        XCTAssertEqual(engine.state["command.C.failed"], .bool(false))
        XCTAssertEqual(key.resolved(with: engine.state).color, "#22252A")
    }

    func testMacOnlyActionExplainsItself() async {
        let (engine, _, _) = makeEngine([Command(id: "C", name: "x", steps: [Step(action: "ui.click", ["target": ["label": "OK"]])])])
        let run = await engine.run(commandID: "C")
        #if !os(macOS)
        XCTAssertEqual(run.failure?.message, "UI > Click only works in the Mac app.")
        #endif
    }

    func testDestructiveCommandsPrepareFirst() async {
        let c = Command(id: "C", name: "x", steps: [rec("a")], destructive: true)
        let (engine, _, host) = makeEngine([c])
        _ = await engine.run(commandID: "C")
        XCTAssertTrue(host.preparedDestructive)
    }

    func testLiveStateAndEvents() async {
        final class Events: @unchecked Sendable { var keys: [String] = []; let l = NSLock() }
        let ev = Events()
        let c = Command(id: "C", name: "x", steps: [rec("a")])
        let (engine, _, _) = makeEngine([c])
        engine.onEvent = { e in
            ev.l.lock(); defer { ev.l.unlock() }
            switch e {
            case .runStarted: ev.keys.append("start")
            case .stepFinished: ev.keys.append("step")
            case .runFinished: ev.keys.append("finish")
            case .stateChanged(let k, let v): ev.keys.append("\(k)=\(v)")
            case .stepStarted: break
            }
        }
        _ = await engine.run(commandID: "C")
        XCTAssertEqual(ev.keys, ["start", "command.C.running=true", "step", "command.C.running=false", "command.C.lastStatus=passed", "finish"])
    }

    func testShellAndFileActions() async throws {
        let dir = tempDir()
        let c = Command(id: "C", name: "x", steps: [
            Step(action: "system.shell", ["command": .string("echo hello > '\(dir.path)/mix.wav' && echo made"), "saveAs": "out"]),
            Step(action: "files.rename", ["path": .string(dir.path + "/mix.wav"), "to": "Song v3.wav"]),
            Step(action: "files.copy", ["path": .string(dir.path + "/Song v3.wav"), "to": .string(dir.path + "/copy.wav")]),
            Step(action: "files.list", ["path": .string(dir.path), "pattern": "*.wav", "saveAs": "files"]),
            Step(action: "test.record", ["value": "{{out}} {{files.0}}"]),
        ])
        let (engine, r, _) = makeEngine([c])
        let run = await engine.run(commandID: "C")
        XCTAssertEqual(run.status, .passed, run.failure?.message ?? "")
        XCTAssertEqual(r.all, ["made \(dir.path)/Song v3.wav"])
        XCTAssertTrue(FileManager.default.fileExists(atPath: dir.path + "/copy.wav"))
    }

    func testShellFailureMessage() async {
        let c = Command(id: "C", name: "x", steps: [Step(action: "system.shell", ["command": "echo nope >&2; exit 3"])])
        let (engine, _, _) = makeEngine([c])
        let run = await engine.run(commandID: "C")
        XCTAssertEqual(run.failure?.message, "The shell command exited with code 3. It said: nope")
    }

    /// A command that ends right after it writes must not lose what it wrote.
    func testShellKeepsOutputWrittenJustBeforeExit() async throws {
        let short = try await withThrowingTaskGroup(of: String.self) { group in
            for i in 0..<400 { group.addTask { try await Shell.run("/bin/sh", ["-c", "echo line \(i)"]) } }
            var bad = 0
            for try await out in group where !out.hasPrefix("line ") { bad += 1 }
            return bad
        }
        XCTAssertEqual(short, 0, "of 400 commands lost their output")
    }

    func testMissingFileMessage() async {
        let c = Command(id: "C", name: "x", steps: [Step(action: "files.move", ["path": "/nonexistent/x.wav", "to": "/tmp"])])
        let (engine, _, _) = makeEngine([c])
        let run = await engine.run(commandID: "C")
        XCTAssertEqual(run.failure?.message, "There's no file at /nonexistent/x.wav.")
    }

    func testTextFilesAndFolders() async throws {
        let dir = tempDir().path, log = dir + "/a/b/log.txt"
        try FileManager.default.createDirectory(atPath: dir + "/a", withIntermediateDirectories: true)
        try Data([0x63, 0x61, 0x66, 0xE9]).write(to: URL(fileURLWithPath: dir + "/a/old.txt")) // "café" in Latin-1
        try Data().write(to: URL(fileURLWithPath: dir + "/a/.hidden.txt"))
        let c = Command(id: "C", name: "x", steps: [
            Step(action: "files.createFolder", ["path": .string(dir + "/a/b")]),
            Step(action: "files.writeText", ["path": .string(log), "text": "one\n"]),
            Step(action: "files.writeText", ["path": .string(log), "text": "two é\n", "append": .bool(true)]),
            Step(action: "files.readText", ["path": .string(log), "saveAs": "text"]),
            Step(action: "files.readText", ["path": .string(dir + "/a/old.txt"), "saveAs": "old"]),
            Step(action: "files.list", ["path": .string(dir), "pattern": "*.txt", "saveAs": "flat"]),
            Step(action: "files.list", ["path": .string(dir), "pattern": "*.txt", "recursive": .bool(true), "saveAs": "deep"]),
            Step(action: "test.record", ["value": "{{text}}{{old}} {{deep.0}} {{deep.1}} [{{flat.0}}{{deep.2}}]"]),
        ])
        let (engine, r, _) = makeEngine([c])
        let run = await engine.run(commandID: "C")
        XCTAssertEqual(run.status, .passed, run.failure?.message ?? "")
        XCTAssertEqual(r.all.count, 1)
        XCTAssertTrue(r.all[0].hasPrefix("one\ntwo é\ncafé \(log) \(dir)/a/old.txt ["), r.all[0])
        #if os(macOS)
        // A file moved to the Trash is gone from its folder, and one that isn't there is an error.
        let trash = Command(id: "T", name: "t", steps: [Step(action: "files.trash", ["path": .string(log), "saveAs": "put"])])
        var t = await makeEngine([trash]).0.run(trash, options: RunOptions(returnVariables: true))
        XCTAssertEqual(t.status, .passed, t.steps.first?.message ?? "")
        XCTAssertFalse(FileManager.default.fileExists(atPath: log))
        if let put = t.variables?["put"]?.stringValue { XCTAssertTrue(FileManager.default.fileExists(atPath: put), put); try? FileManager.default.removeItem(atPath: put) }
        t = await makeEngine([trash]).0.run(trash)
        XCTAssertEqual(t.status, .failed)
        #endif

        let lost = Command(id: "D", name: "y", steps: [Step(action: "files.writeText", ["path": .string(dir + "/none/x.txt"), "text": "x"])])
        let (second, _, _) = makeEngine([lost])
        let failed = await second.run(commandID: "D")
        XCTAssertEqual(failed.failure?.message, "There's no file at \(dir)/none.")
    }

    func testPackReviewBlocksFirstRun() async {
        let c = Command(id: "C", name: "Uploader", steps: [Step(action: "system.shell", ["command": "true"])])
        let (engine, _, _) = makeEngine([c])
        engine.needsReview = { _ in true }
        let blocked = await engine.run(commandID: "C")
        XCTAssertEqual(blocked.status, .failed)
        XCTAssertTrue(blocked.failure!.message.contains("Review it once"))
        let ok = await engine.run(commandID: "C", options: RunOptions(reviewed: true))
        XCTAssertEqual(ok.status, .passed)
    }

    func testAKeyIsntTypedIntoAFieldSomeoneIsEditing() async {
        // Pressing goes through the Mac's handler; this one asks the same question first.
        func run(_ steps: [Step], editing: Bool = true) async -> RunRecord {
            let c = Command(id: "k", name: "Project settings", app: "com.apple.logic10", steps: steps)
            let (engine, _, _) = makeEngine([c]) { registry, _ in
                registry.register("ui.click") { _, _ in .bool(true) }
                registry.register("app.activate") { _, _ in .bool(true) }
                registry.register("keys.press") { step, ctx in
                    let chord = KeyChord(parsing: step["key"]?.stringValue ?? "")!
                    if let problem = ctx.typingProblem(chord, app: "Logic Pro", isEditing: { editing }) { throw AutomationError.actionFailed(problem) }
                    return .bool(true)
                }
            }
            return await engine.run(c)
        }
        func press(_ k: String) -> Step { Step(action: "keys.press", ["key": .string(k)]) }
        let click = Step(action: "ui.click", ["target": .object(["role": "textField"])]), activate = Step(action: "app.activate", [:])
        var r = await run([activate, press("opt+p")])
        XCTAssertEqual(r.status, .failed)
        XCTAssertTrue(r.steps[1].message?.contains("text field in Logic Pro") ?? false, "\(r.steps)")
        r = await run([press("opt+p")], editing: false); XCTAssertEqual(r.status, .passed)
        r = await run([press("cmd+s")]); XCTAssertEqual(r.status, .passed, "Command keys don't type")
        r = await run([press("return")]); XCTAssertEqual(r.status, .passed, "Return ends the edit")
        r = await run([click, press("a")]); XCTAssertEqual(r.status, .passed, "the command put the cursor there itself")
    }
}

import XCTest
@testable import Engine
import Actions

final class CalculationTests: XCTestCase {
    func eval(_ s: String, _ vars: [String: Double] = [:]) throws -> Double { try Calculation.evaluate(s) { vars[$0] } }

    func testArithmetic() throws {
        XCTAssertEqual(try eval("1 + 2 * 3"), 7)
        XCTAssertEqual(try eval("(1 + 2) * 3"), 9)
        XCTAssertEqual(try eval("-2 + 10 / 4"), 0.5)
        XCTAssertEqual(try eval("7 % 3"), 1)
        XCTAssertEqual(try eval("tempo + 1", ["tempo": 120]), 121)
        XCTAssertEqual(try eval("surfaceValue * 2 - 1", ["surfaceValue": 0.25]), -0.5)
        XCTAssertEqual(try eval("track.count - 1", ["track.count": 8]), 7, "dotted names, as in templates")
    }

    func testFunctions() throws {
        XCTAssertEqual(try eval("clamp(tempo + 50, 20, 999)", ["tempo": 980]), 999)
        XCTAssertEqual(try eval("round(1.2345, 2)"), 1.23)
        XCTAssertEqual(try eval("round(2.5)"), 3)
        XCTAssertEqual(try eval("max(1, 5, 3) + min(4, 2)"), 7)
        XCTAssertEqual(try eval("floor(-1.5) + ceil(1.2) + abs(-3)"), 3)
    }

    func testPlainMessages() {
        func message(_ s: String) -> String { do { _ = try eval(s); return "" } catch { return "\(error)" } }
        XCTAssertEqual(message("tempo + 1"), "tempo has no number. Set it in an earlier step, or check its spelling.")
        XCTAssertEqual(message("1 / 0"), "Can't divide by zero.")
        XCTAssertEqual(message("(1 + 2"), "A ( has no matching ).")
        XCTAssertEqual(message("sqrt(4)"), "There's no sqrt(). Use min, max, round, floor, ceil, abs or clamp.")
        XCTAssertEqual(message("1 +"), "The calculation ends too soon.")
        XCTAssertEqual(message("2 3"), "Didn't understand \"3\" in 2 3.")
        XCTAssertEqual(message(" "), "The calculation is empty.")
    }

    func testNumbersFromVariables() {
        XCTAssertEqual(Calculation.number(.string(" 120.5 ")), 120.5)
        XCTAssertEqual(Calculation.number(.bool(true)), 1)
        XCTAssertNil(Calculation.number(.string("loud")))
    }

    func testCalculateStepSavesItsResult() async {
        let c = Command(id: "C", name: "Tempo up", inputs: [CommandInput(key: "tempo", prompt: "Tempo")], steps: [
            Step(action: "system.calculate", ["expression": "tempo + 1", "saveAs": "tempo"]),
            Step(action: "system.calculate", ["expression": "{{tempo}} * 2", "saveAs": "double"]),
            Step(action: "test.record", ["value": "{{tempo}} {{double}}"]),
        ])
        let (engine, r, _) = makeEngine([c])
        let run = await engine.run(commandID: "C", options: RunOptions(inputs: ["tempo": "120"]))
        XCTAssertEqual(run.status, .passed, run.failure?.message ?? "")
        XCTAssertEqual(r.all, ["121 242"], "text input becomes a number; whole results show without .0")
        let bad = Command(id: "B", name: "Bad", steps: [Step(action: "system.calculate", ["expression": "nope + 1"])])
        let (e2, _, _) = makeEngine([bad])
        let failed = await e2.run(commandID: "B")
        XCTAssertEqual(failed.status, .failed)
        XCTAssertTrue(failed.failure?.message.contains("nope has no number") ?? false, failed.failure?.message ?? "")
    }

    func testBracedNamesAreReadByCalculateItself() async throws {
        XCTAssertEqual(try eval("{{tempo}} + 1", ["tempo": 120]), 121)
        XCTAssertEqual(try eval("{{ tempo ?? 100 }} + 1"), 101, "a default stands in for a name that isn't set")
        XCTAssertThrowsError(try eval("{{tempo + 1"))
        // An unset {{name}} used to be filled in as nothing before Calculate saw it, so "{{tempo}} + 1" gave 1.
        let c = Command(id: "U", name: "Unset", steps: [Step(action: "system.calculate", ["expression": "{{tempo}} + 1", "saveAs": "t"])])
        let (engine, _, _) = makeEngine([c])
        let run = await engine.run(commandID: "U")
        XCTAssertEqual(run.status, .failed)
        XCTAssertTrue(run.failure?.message.contains("tempo has no number") ?? false, run.failure?.message ?? "")
        // An expression that is only a name works, braced or not.
        let one = Command(id: "O", name: "One", steps: [Step(action: "system.calculate", ["expression": "{{surfaceValue}}", "saveAs": "v"]),
                                                       Step(action: "test.record", ["value": "{{v}}"])])
        let (e2, r2, _) = makeEngine([one])
        let ok = await e2.run(commandID: "O", options: RunOptions(inputs: ["surfaceValue": "0.5"]))
        XCTAssertEqual(ok.status, .passed, ok.failure?.message ?? "")
        XCTAssertEqual(r2.all, ["0.5"])
    }

    func testDigitsAndLoopNumbers() async {
        XCTAssertEqual(Calculation.padded(7, digits: 2), "07")
        XCTAssertEqual(Calculation.padded(123, digits: 2), "123")
        XCTAssertEqual(Calculation.padded(-4.6, digits: 3), "-005")
        // For each gives iteration (1, 2, 3) as Repeat does; Calculate pads it for names like "Take 01".
        let c = Command(id: "N", name: "Number takes", steps: [
            Step(action: "flow.forEach", ["items": .array([.string("Kick"), .string("Snare")]), "steps": .array([
                .object(["action": .string("system.calculate"), "expression": .string("iteration"), "digits": .number(2), "saveAs": .string("n")]),
                .object(["action": .string("test.record"), "value": .string("{{item}} {{n}} {{index}}")]),
            ])]),
        ])
        let (engine, r, _) = makeEngine([c])
        let run = await engine.run(commandID: "N")
        XCTAssertEqual(run.status, .passed, run.failure?.message ?? "")
        XCTAssertEqual(r.all, ["Kick 01 0", "Snare 02 1"])
    }

    func testNextNumber() async {
        XCTAssertEqual(Calculation.nextNumber("Mix v12"), "Mix v13")
        XCTAssertEqual(Calculation.nextNumber("Take 07"), "Take 08")
        XCTAssertEqual(Calculation.nextNumber("Take 099"), "Take 100")
        XCTAssertEqual(Calculation.nextNumber("Song 2 Mix 3"), "Song 2 Mix 4", "the last number")
        XCTAssertEqual(Calculation.nextNumber("Mix v3.wav"), "Mix v4.wav")
        XCTAssertEqual(Calculation.nextNumber("Final mix"), "Final mix 2")
        XCTAssertEqual(Calculation.nextNumber("Final mix.logicx"), "Final mix 2.logicx", "Logic's Save As shows the extension")
        XCTAssertEqual(Calculation.nextNumber("Final mix.ptx", start: 1), "Final mix 1.ptx")
        let c = Command(id: "V", name: "Version up", steps: [Step(action: "text.nextNumber", ["text": "{{name}}", "saveAs": "name"]),
                                                             Step(action: "test.record", ["value": "{{name}}"])])
        let (engine, r, _) = makeEngine([c])
        let run = await engine.run(commandID: "V", options: RunOptions(inputs: ["name": "Ballad v9"]))
        XCTAssertEqual(run.status, .passed, run.failure?.message ?? "")
        XCTAssertEqual(r.all, ["Ballad v10"])
    }

    func testDryRunDoesntBlameAValueAPreviewedWindowWouldGive() async {
        // As in Save as next version: a previewed step, then a name it would have shown, then the next number of it.
        let c = Command(id: "D", name: "Save next", steps: [
            Step(action: "system.notify", ["title": "Save As"]),
            Step(action: "text.nextNumber", ["text": "{{name}}", "saveAs": "name"]),
            Step(action: "system.calculate", ["expression": "{{take}} + 1", "saveAs": "take"]),
        ])
        let (engine, _, _) = makeEngine([c])
        let run = await engine.run(commandID: "D", options: RunOptions(dryRun: true))
        XCTAssertEqual(run.status, .passed, run.failure?.message ?? "")
        XCTAssertTrue(run.steps.dropFirst().allSatisfy { $0.message?.hasPrefix(Engine.notCheckedMessage) == true }, "\(run.steps.map(\.message))")
        // Without a previewed step before it, an empty name is still an error in a dry run.
        let bare = Command(id: "E", name: "Bare", steps: [Step(action: "text.nextNumber", ["text": "{{name}}"])])
        let (e2, _, _) = makeEngine([bare])
        let failed = await e2.run(commandID: "E", options: RunOptions(dryRun: true))
        XCTAssertEqual(failed.status, .failed)
    }

    func testBareNamesAreCheckedLikePlaceholders() {
        XCTAssertEqual(Calculation.names(in: "clamp(track.count - 1, 0, max) + {{other}} * 2.5"), ["track", "max"])
        let c = Command(id: "T", name: "Tempo", inputs: [CommandInput(key: "tempo", prompt: "Tempo")], steps: [
            Step(action: "system.calculate", ["expression": "round(tempoo) + 1", "saveAs": "next"]),
        ])
        let unknown = VariableScope.unknown(in: c)
        XCTAssertEqual(unknown.map(\.name), ["tempoo"])
        XCTAssertEqual(unknown.first?.message, "step 1 uses tempoo, which nothing in the command sets. Did you mean tempo?")
    }
}

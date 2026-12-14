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
}

#if canImport(JavaScriptCore)
import XCTest
import Engine
import Actions
@testable import ScriptAPI

final class StopScriptTests: XCTestCase {
    final class Host: AutomationHost, @unchecked Sendable {
        func appVersion(_ bundleID: String) -> String? { nil }
        func prompt(_ input: CommandInput, commandName: String) async throws -> JSONValue { .null }
    }
    final class Count: @unchecked Sendable {
        private let lock = NSLock()
        private var n = 0
        func add() { lock.withLock { n += 1 } }
        var value: Int { lock.withLock { n } }
    }

    /// Runs a script, presses Stop while its first step waits, and gives how many later steps ran.
    private func stepsAfterStop(_ source: String) async -> (after: Int, status: RunRecord.Status) {
        let started = expectation(description: "the first step started"), after = Count()
        let registry = ActionRegistry()
        PortableActions.register(registry)
        registry.register("test.wait") { _, ctx in
            started.fulfill()
            while true { try ctx.checkCancelled(); try await Task.sleep(nanoseconds: 5_000_000) }
        }
        registry.register("test.after") { _, _ in after.add(); return .null }
        let engine = Engine(registry: registry, host: Host(), resolve: { _ in nil })
        engine.scriptRunner = JSRunner()
        let run = Task { await engine.run(Command(id: "s", name: "S", kind: .script(source: source))) }
        await fulfillment(of: [started], timeout: 10)
        engine.panic()
        let record = await run.value
        try? await Task.sleep(nanoseconds: 100_000_000)
        return (after.value, record.status)
    }

    func testAScriptThatCatchesTheStopGetsNoMoreSteps() async {
        let r = await stepsAfterStop(#"try { __sync("test.wait", {}); } catch (e) {} __sync("test.after", {});"#)
        XCTAssertEqual(r.after, 0)
        XCTAssertEqual(r.status, .cancelled)
    }

    func testAnAwaitedStepIsStoppedTheSameWay() async {
        let r = await stepsAfterStop(#"try { await action("test.wait", {}); } catch (e) {} await action("test.after", {});"#)
        XCTAssertEqual(r.after, 0)
        XCTAssertEqual(r.status, .cancelled)
    }

    func testCheckForCancellationEndsALoop() async {
        let r = await stepsAfterStop(#"try { __sync("test.wait", {}); } catch (e) {} while (true) { sf.engine.checkForCancellation(); }"#)
        XCTAssertEqual(r.status, .cancelled)
    }
}
#endif

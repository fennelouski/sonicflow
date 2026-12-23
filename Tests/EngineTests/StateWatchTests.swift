import XCTest
@testable import Engine

final class StateWatchTests: XCTestCase {
    let pt = "com.avid.ProTools"

    /// An engine whose menu.isChecked answers from a dictionary of menu paths, or throws for paths not in it.
    func engine(_ menus: [String: Bool], reads: ReadCounter = ReadCounter()) -> Engine {
        let registry = ActionRegistry()
        registry.register("menu.isChecked") { step, _ in
            var items: [String] = []
            if case .array(let a)? = step.json["path"] { for v in a { if case .string(let s) = v { items.append(s) } } }
            let path = items.joined(separator: " > ")
            reads.add(path)
            guard let on = menus[path] else { throw AutomationError.menuItemNotFound(items) }
            return .bool(on)
        }
        registry.register("menu.click") { _, _ in .null }
        return Engine(registry: registry, host: TestHost(), resolve: { _ in nil })
    }

    func testSetsStateKeysFromTickedMenuItems() async {
        let e = engine(["Options > Loop Playback": true, "Options > Click": false])
        let w = StateWatcher()
        w.set([StateWatch(key: "protools.loop", app: pt, menu: ["Options", "Loop Playback"]),
               StateWatch(key: "protools.click", app: pt, menu: ["Options", "Click"])])
        let changed = await w.poll(frontmostApp: pt, engine: e)
        XCTAssertEqual(Set(changed), ["protools.loop", "protools.click"])
        XCTAssertEqual(e.state["protools.loop"], .bool(true))
        XCTAssertEqual(e.state["protools.click"], .bool(false))
        // Nothing changed, so nothing is reported and no state event is sent again.
        let again = await w.poll(frontmostApp: pt, engine: e)
        XCTAssertEqual(again, [])
    }

    func testOnlyReadsTheAppInFront() async {
        let reads = ReadCounter()
        let e = engine(["Options > Loop Playback": true], reads: reads)
        let w = StateWatcher()
        w.set([StateWatch(key: "protools.loop", app: pt, menu: ["Options", "Loop Playback"])])
        _ = await w.poll(frontmostApp: "com.apple.logic10", engine: e)
        _ = await w.poll(frontmostApp: nil, engine: e)
        XCTAssertEqual(reads.all, [])
        XCTAssertNil(e.state["protools.loop"])
    }

    func testPausesAWatchAfterRepeatedFailures() async {
        let reads = ReadCounter()
        let e = engine(["Options > Click": true], reads: reads)
        let w = StateWatcher()
        w.set([StateWatch(key: "protools.loop", app: pt, menu: ["Options", "Loop Playbak"]),
               StateWatch(key: "protools.click", app: pt, menu: ["Options", "Click"])])
        for _ in 0..<(StateWatcher.failureLimit + 2) { _ = await w.poll(frontmostApp: pt, engine: e) }
        XCTAssertEqual(reads.all.filter { $0 == "Options > Loop Playbak" }.count, StateWatcher.failureLimit)
        XCTAssertEqual(w.paused.map(\.watch.key), ["protools.loop"])
        XCTAssertFalse(w.paused[0].reason.isEmpty)
        // The other watch keeps working.
        XCTAssertEqual(e.state["protools.click"], .bool(true))
        // Setting the watches again, as a pack reload does, gives it another go.
        w.set(w.current)
        XCTAssertTrue(w.paused.isEmpty)
    }

    func testQueryRefusesActionsThatChangeThings() async {
        let e = engine([:])
        do {
            _ = try await e.query("menu.click", ["path": .array([.string("File"), .string("Save")])], app: pt)
            XCTFail("menu.click shouldn't be allowed")
        } catch {}
    }

    func testLintFindsBadWatches() {
        let problems = StateWatch.problems([
            StateWatch(key: "protools loop", app: pt, menu: ["Options", "Loop Playback"]),
            StateWatch(key: "command.x.running", app: pt, menu: ["Options"]),
            StateWatch(key: "a", app: "", menu: ["Options", "Click"]),
            StateWatch(key: "a", app: pt, menu: ["Options", "Click"]),
        ])
        XCTAssertEqual(problems.count, 5, problems.joined(separator: "\n"))
        XCTAssertTrue(StateWatch.problems([StateWatch(key: "protools.loop", app: pt, menu: ["Options", "Loop Playback"])]).isEmpty)
    }

    func testProToolsPackWatchesLoopAndClick() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Packs/pro-tools-starter/pack.json")
        let m = try JSONDecoder().decode(PackManifest.self, from: Data(contentsOf: url))
        XCTAssertEqual(Set((m.stateWatches ?? []).map(\.key)), ["protools.loop", "protools.click", "protools.mixTracks"]) // the last is the track banks' list
        XCTAssertTrue(StateWatch.problems(m.stateWatches ?? []).isEmpty)
    }

    func testLoopKeyLightsFromWatchedState() {
        let b = DeckButton(id: "b", position: 0, label: "Loop on", commandID: "pt-loop",
                           stateRules: [StateRule(key: "command.pt-loop.running", color: "#1F3B35"),
                                        StateRule(key: "protools.loop", color: "#1F3B35", label: "Loop is on")])
        XCTAssertEqual(b.resolved(with: ["protools.loop": JSONValue.bool(true)]).label, "Loop is on")
        XCTAssertEqual(b.resolved(with: ["protools.loop": JSONValue.bool(false)]).label, "Loop on")
    }
}

final class ReadCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var reads: [String] = []
    func add(_ s: String) { lock.lock(); reads.append(s); lock.unlock() }
    var all: [String] { lock.lock(); defer { lock.unlock() }; return reads }
}

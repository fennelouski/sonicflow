import XCTest
@testable import Engine

final class TrackBankTests: XCTestCase {
    private func bank(rows: Int = 3, columns: Int = 5, own: [Int] = [9, 14]) -> Deck {
        var d = Deck(id: "bank", name: "Bank", rows: rows, columns: columns, buttons: own.map { DeckButton(position: $0, label: "Own", commandID: "own") })
        d.list = DeckList(stateKey: "tracks", commandID: "solo")
        d.list?.parts = [.init(commandID: "solo", litBy: "soloed", litColor: "#111111"), .init(commandID: "mute", litBy: "muted"),
                         .init(commandID: "arm", litBy: "recordArmed", onlyIf: "armable")]
        return d
    }

    private func track(_ name: String, soloed: Bool = false, armable: Bool = true) -> JSONValue {
        .object(["name": .string(name), "soloed": .bool(soloed), "muted": .bool(false), "recordArmed": .bool(false), "armable": .bool(armable)])
    }

    private func at(_ d: Deck, _ pos: Int) -> String? { d.button(at: pos).map { "\($0.label) \($0.commandID ?? "page")" } }

    func testEachTrackGetsAColumnLitByItsOwnState() {
        let state: [String: JSONValue] = ["tracks": .array([track("Kick"), track("Vox", soloed: true), track("Verb", armable: false)])]
        let d = bank().expanded(state: state)
        XCTAssertEqual([0, 5, 10].map { at(d, $0) }, ["Kick solo", "Kick mute", "Kick arm"])
        XCTAssertEqual(d.button(at: 1)?.color, "#111111", "Vox is soloed")
        XCTAssertNil(d.button(at: 0)?.color)
        XCTAssertNil(d.button(at: 6)?.color, "its mute key isn't lit by its solo")
        XCTAssertNotNil(d.button(at: 7)); XCTAssertNil(d.button(at: 12), "an aux has no arm key")
        XCTAssertEqual(d.button(at: 1)?.inputs?["itemTitle"], .string("Vox"))
        XCTAssertNil(d.button(at: 4), "they fit, so there's no More")
        XCTAssertEqual(at(d, 9), "Own own")
    }

    func testPagesByColumnAndWraps() {
        var state: [String: JSONValue] = ["tracks": .array((1...9).map { track("T\($0)") })]
        let deck = bank()
        XCTAssertEqual(deck.listPageCount(state: state), 3)
        XCTAssertEqual(deck.expanded(state: state).button(at: 4)?.label, "More 1/3")
        state[deck.listPageKey] = .number(2)
        let last = deck.expanded(state: state)
        XCTAssertEqual(at(last, 0), "T9 solo"); XCTAssertNil(last.button(at: 1))
        XCTAssertEqual(deck.listPage(after: 1, state: state), 0)
    }

    func testAnXLHasEightTracksAndGoesBothWays() {
        let state: [String: JSONValue] = ["tracks": .array((1...20).map { track("T\($0)") })]
        let d = bank(rows: 4, columns: 8, own: Array(26..<32)).expanded(state: state)
        XCTAssertEqual(at(d, 7), "T8 solo")
        XCTAssertEqual(d.button(at: 24)?.pageStep, -1)
        XCTAssertEqual(d.button(at: 25)?.pageStep, 1)
        XCTAssertEqual(d.button(at: 25)?.label, "More 1/3")
        XCTAssertEqual(Set(d.buttons.map(\.position)).count, d.buttons.count, "no two keys share a place")
    }

    func testWithNoSpareKeyTheLastColumnMakesRoomForMore() {
        let deck = bank(own: [])
        let five: [String: JSONValue] = ["tracks": .array((1...5).map { track("T\($0)") })]
        XCTAssertEqual(at(deck.expanded(state: five), 4), "T5 solo")
        let six: [String: JSONValue] = ["tracks": .array((1...6).map { track("T\($0)") })]
        XCTAssertEqual(deck.listPageCount(state: six), 2)
        XCTAssertEqual(deck.expanded(state: six).button(at: 4)?.label, "More 1/2")
    }

    func testProblems() {
        XCTAssertEqual(bank().listProblems { _ in true }, [])
        XCTAssertEqual(bank().listProblems { $0 != "mute" }.count, 1)
        XCTAssertEqual(bank(rows: 2).listProblems { _ in true }.count, 1, "three keys a track need three rows")
    }

    // MARK: Asking Pro Tools

    private let pt = "com.avid.ProTools"
    private let watch = StateWatch(key: "tracks", app: "com.avid.ProTools", action: "ptsl.tracks", params: ["only": .string("Mix")])

    private func engine(_ answer: @escaping @Sendable () throws -> JSONValue) -> Engine {
        let r = ActionRegistry()
        r.register("ptsl.tracks") { _, _ in try answer() }
        return Engine(registry: r, host: TestHost(), resolve: { _ in nil })
    }

    func testAsksOnlyWhileShownAndNotTooOften() async {
        let reads = ReadCounter()
        let e = engine { reads.add("ask"); return .array([.string("Vox")]) }
        let w = StateWatcher(); w.set([watch])
        w.isShown = { _ in false }
        let t = Date()
        _ = await w.poll(frontmostApp: pt, engine: e, now: t)
        XCTAssertEqual(reads.all.count, 0, "nothing on show uses it")
        w.isShown = { $0 == "tracks" }
        let first = await w.poll(frontmostApp: pt, engine: e, now: t)
        XCTAssertEqual(first, ["tracks"])
        XCTAssertEqual(e.state["tracks"], .array([.string("Vox")]))
        _ = await w.poll(frontmostApp: pt, engine: e, now: t.addingTimeInterval(1))
        XCTAssertEqual(reads.all.count, 1)
        _ = await w.poll(frontmostApp: pt, engine: e, askNow: true, now: t.addingTimeInterval(1))
        XCTAssertEqual(reads.all.count, 2, "after a command it asks at once")
        _ = await w.poll(frontmostApp: "com.apple.logic10", engine: e, now: t.addingTimeInterval(9))
        XCTAssertEqual(reads.all.count, 2)
    }

    func testStopsShowingOldTracksWhenProToolsStopsAnswering() async {
        let reads = ReadCounter()
        let e = engine { reads.add("ask"); throw AutomationError.actionFailed("isn't answering") }
        e.setState("tracks", .array([.string("Vox")]))
        let w = StateWatcher(); w.set([watch])
        var t = Date()
        for _ in 0..<2 { _ = await w.poll(frontmostApp: pt, engine: e, now: t); t += StateWatcher.askEvery }
        XCTAssertEqual(e.state["tracks"], .array([.string("Vox")]), "a missed answer or two changes nothing")
        _ = await w.poll(frontmostApp: pt, engine: e, now: t)
        XCTAssertEqual(e.state["tracks"], .array([]))
        _ = await w.poll(frontmostApp: pt, engine: e, now: t.addingTimeInterval(5))
        XCTAssertEqual(reads.all.count, 3, "then it asks less often")
        _ = await w.poll(frontmostApp: pt, engine: e, now: t.addingTimeInterval(StateWatcher.askAgainAfter))
        XCTAssertEqual(reads.all.count, 4, "but keeps asking, unlike a menu watch")
        XCTAssertTrue(w.paused.isEmpty, "Pro Tools being closed isn't a problem to report")
    }

    func testWatchProblems() {
        XCTAssertEqual(StateWatch.problems([watch]), [])
        XCTAssertEqual(StateWatch.problems([StateWatch(key: "a", app: pt, action: "ptsl.trackState")]).count, 1, "it changes something")
        XCTAssertEqual(StateWatch.problems([StateWatch(key: "a", app: pt, action: "nope")]).count, 1)
    }

    func testMixTracksAndNamesWithCommas() {
        func t(_ name: String, _ type: String, hidden: Bool = false) -> JSONValue {
            .object(["name": .string(name), "type": .string(type), "track_attributes": .object(["is_hidden": .bool(hidden)])])
        }
        let all = PTSL.tracks(.object(["track_list": .array([t("Vox", "TT_Audio"), t("Verb", "TT_Aux"), t("Out", "TT_Master"), t("Old", "TT_Audio", hidden: true)])]))
        let mix = PTSL.filter(all, only: "Mix")
        XCTAssertEqual(mix.map { $0["name"] }, [.string("Vox"), .string("Verb")])
        XCTAssertEqual(mix.map { $0["armable"] }, [.bool(true), .bool(false)])
        XCTAssertEqual(PTSL.trackNames(.string("Gtr, left"), in: ["Gtr, left", "Gtr"]), ["Gtr, left"])
        XCTAssertEqual(PTSL.trackNames(.string("Gtr, Vox"), in: ["Gtr", "Vox"]), ["Gtr", "Vox"])
    }
}

import XCTest
@testable import Engine

final class TargetAndDeckTests: XCTestCase {
    final class Node {
        let title: String
        var kids: [Node]
        init(_ title: String, _ kids: [Node] = []) { self.title = title; self.kids = kids }
    }

    // An Edit window with two track headers, each with a Mute button, and a Mute button outside both.
    let window = Node("Edit: Song", [
        Node("Mute"),
        Node("Bass - Audio Track ", [Node("Track name"), Node("Mute")]),
        Node("Vocal - Audio Track ", [Node("Track name"), Node("Inserts A-E", [Node("Insert selector A")]), Node("Mute")]),
    ])

    func search(_ title: String, inside: String? = nil) -> [Node] {
        TreeSearch.all(from: window, children: { $0.kids }, matches: { $0.title == title },
                       inside: inside.map { p in { Wildcard.matches(p, $0.title.trimmingCharacters(in: .whitespaces)) } })
    }

    func testASearchStopsWhenItsStepIsStopped() async {
        final class Seen: @unchecked Sendable { var count = 0 }
        let seen = Seen()
        let search = Task { () -> Int in
            withUnsafeCurrentTask { $0?.cancel() }
            return TreeSearch.all(from: 0, children: { [$0 + 1] }, matches: { _ in seen.count += 1; return true }).count
        }
        let found = await search.value
        XCTAssertEqual(found, 0)
        XCTAssertEqual(seen.count, 0, "a stopped search asks the app about nothing more")
    }

    func testWithinScopesTheSearchToOneContainer() {
        XCTAssertEqual(search("Mute").count, 3)
        let vocal = search("Mute", inside: "Vocal - * Track")
        XCTAssertEqual(vocal.count, 1)
        XCTAssertTrue(vocal[0] === window.kids[2].kids[2])
        XCTAssertEqual(search("Insert selector A", inside: "Vocal - * Track").count, 1, "reaches nested controls")
        XCTAssertTrue(search("Insert selector A", inside: "Bass - * Track").isEmpty)
        XCTAssertEqual(search("Mute", inside: "* - * Track").count, 2, "every track header, not the loose button")
    }

    func testTargetWithinIsDescribedAndSaved() throws {
        let t = Target(role: "button", label: "Mute", within: "Vocal - * Track")
        XCTAssertEqual(t.plainDescription, "the Mute button in Vocal - * Track")
        XCTAssertEqual(Target(json: t.toJSON()), t)
        XCTAssertEqual(StepDescriber.describe(Step(action: "ui.click", ["target": t.toJSON(), "modifiers": "cmd"])),
                       "Cmd-click button Mute in Vocal - * Track")
    }

    func testInsideFollowsOneContainerAfterAnother() throws {
        let matches: (Target, Node) -> Bool = { t, n in t.label.map { Wildcard.matches($0, n.title) } ?? true }
        func find(_ t: Target) -> [Node] {
            TreeSearch.descend(from: window, steps: t.inside ?? [], children: { $0.kids }, matches: matches)
                .map { TreeSearch.below($0, t, children: { $0.kids }, matches: matches) } ?? []
        }
        let selector = Target(label: "Insert selector A", inside: [Target(label: "Vocal*"), Target(label: "Inserts A-E")])
        XCTAssertEqual(find(selector).count, 1)
        XCTAssertTrue(find(Target(label: "Insert selector A", inside: [Target(label: "Bass*"), Target(label: "Inserts A-E")])).isEmpty, "not another track's")
        XCTAssertTrue(find(Target(label: "Mute", inside: [Target(label: "* Track ", index: 1)]))[0] === window.kids[2].kids[2], "the second track")
        XCTAssertTrue(find(Target(label: "Mute", inside: [Target(label: "* Track ", index: 5)])).isEmpty)
        XCTAssertEqual(find(Target(inside: [Target(label: "Vocal*")], direct: true)).map(\.title), ["Track name", "Inserts A-E", "Mute"], "its own, not deeper")
        XCTAssertEqual(find(Target(label: "Mute", direct: true)).count, 1, "directly in the window")
        XCTAssertFalse(find(Target(label: "Vocal*", inside: [Target(label: "Vocal*")])).contains { $0 === window.kids[2] }, "a container isn't inside itself")
        XCTAssertEqual(Target(role: "button", label: "Insert selector A", inside: [Target(role: "group", label: "Inserts A-E", within: "Vocal - * Track")]).plainDescription,
                       "the Insert selector A button in the Inserts A-E group in Vocal - * Track")
        XCTAssertEqual(Target(json: selector.toJSON()), selector)
    }

    func testModifierNames() {
        XCTAssertEqual(KeyChord.modifiers(parsing: "shift+cmd"), [.shift, .cmd])
        XCTAssertEqual(KeyChord.modifiers(parsing: "⌘⌥"), [.cmd, .opt])
        XCTAssertEqual(KeyChord.modifiers(parsing: ""), [])
    }

    func testDroppingACommandOnAKey() {
        var d = Deck(id: "D", name: "Mix", rows: 2, columns: 2, buttons: [
            DeckButton(position: 0, label: "Old", commandID: "A", color: "#FF0000",
                       stateRules: [StateRule(key: "command.A.running", color: "#000000"), StateRule(key: "daw.recording", color: "#FF0000")]),
            DeckButton(position: 1, label: "More", subDeckID: "SUB"),
        ])
        d.assign(commandID: "B", label: "Print mix", at: 0)
        d.assign(commandID: "C", label: "Marker", at: 1)
        d.assign(commandID: "D", label: "Empty key", at: 3)
        d.assign(commandID: "E", label: "Off the grid", at: 4)
        XCTAssertEqual(d.buttons.map(\.label), ["Print mix", "Marker", "Empty key"])
        XCTAssertEqual(d.button(at: 0)?.color, "#FF0000", "keeps its look")
        XCTAssertEqual(d.button(at: 0)?.stateRules.map(\.key), ["daw.recording", "command.B.running"])
        XCTAssertNil(d.button(at: 1)?.subDeckID)
        XCTAssertEqual(d.button(at: 1)?.commandID, "C")
    }

    func testDecksFollowTheFocusedWindow() {
        let pt = "com.avid.ProTools"
        var edit = Deck(id: "E", name: "Edit", app: pt); edit.window = "Edit: *"
        var mix = Deck(id: "M", name: "Mix", app: pt); mix.window = "Mix: *"
        let any = Deck(id: "A", name: "Pro Tools", app: pt)
        let sub = Deck(id: "S", name: "Sub", app: pt, parentID: "A")
        let all = [edit, mix, any, sub]
        XCTAssertEqual(Deck.forContext(all, bundleID: pt, windowTitle: "Mix: Song")?.id, "M")
        XCTAssertEqual(Deck.forContext(all, bundleID: pt, windowTitle: "Edit: Song")?.id, "E")
        XCTAssertEqual(Deck.forContext(all, bundleID: pt, windowTitle: "Bounce Mix")?.id, "A", "other windows get the app's plain deck")
        XCTAssertEqual(Deck.forContext(all, bundleID: pt, windowTitle: nil)?.id, "A")
        XCTAssertNil(Deck.forContext([edit], bundleID: pt, windowTitle: "Bounce Mix"), "no plain deck, no switch")
        XCTAssertNil(Deck.forContext(all, bundleID: pt, windowTitle: "Bounce Mix", windowOnly: true), "a dialog keeps the deck")
        XCTAssertEqual(Deck.forContext(all, bundleID: pt, windowTitle: "Mix: Song", windowOnly: true)?.id, "M")
        XCTAssertNil(Deck.forContext(all, bundleID: "com.apple.finder", windowTitle: nil))
        var tracking = Deck(id: "T", name: "Tracking", app: pt); tracking.isAppDefault = true
        XCTAssertEqual(Deck.forContext(all + [tracking], bundleID: pt, windowTitle: "Bounce Mix")?.id, "T", "the app's default beats name order")
        XCTAssertEqual(Deck.forContext(all + [tracking], bundleID: pt, windowTitle: "Mix: Song")?.id, "M", "a window match still wins")
        let old = try? JSONDecoder().decode(Deck.self, from: Data(#"{"schemaVersion":1,"id":"X","name":"x","rows":1,"columns":1,"buttons":[]}"#.utf8))
        XCTAssertNotNil(old, "older files have no window")
    }

    func testFirstFreePosition() {
        var d = Deck(id: "D", name: "x", rows: 2, columns: 2)
        XCTAssertEqual(d.firstFreePosition, 0)
        d.set(DeckButton(position: 0, label: "Go", commandID: "C"))
        d.set(DeckButton(position: 1, label: "", subDeckID: "S"))
        d.set(DeckButton(position: 2, label: "  ", color: "#FF0000"))
        XCTAssertEqual(d.firstFreePosition, 2, "a coloured key with no label or command is free")
        d.assign(commandID: "C2", label: "Two", at: 2)
        d.assign(commandID: "C3", label: "Three", at: d.firstFreePosition!)
        XCTAssertNil(d.firstFreePosition)
    }

    func testSubDecksGetABackKeyOnHardware() {
        var top = Deck(id: "T", name: "Top", rows: 2, columns: 2)
        XCTAssertNil(top.backPosition, "top-level decks have no Back")
        top.set(DeckButton(position: 0, label: "More", subDeckID: "S"))
        var sub = Deck(id: "S", name: "More", rows: 2, columns: 2, parentID: "T")
        XCTAssertEqual(sub.backPosition, 0)
        XCTAssertEqual(sub.hardwareButton(at: 0)?.label, "Back")
        sub.set(DeckButton(position: 0, label: "Go", commandID: "C"))
        XCTAssertEqual(sub.backPosition, 1, "the first free key")
        XCTAssertEqual(sub.hardwareButton(at: 0)?.label, "Go")
        sub.set(DeckButton(position: 3, label: "back"))
        XCTAssertEqual(sub.backPosition, 3, "your own Back key wins")
        XCTAssertEqual(sub.hardwareButton(at: 3)?.label, "back")
        sub.buttons.removeAll { $0.position == 3 }
        for i in 1..<4 { sub.set(DeckButton(position: i, label: "K\(i)", commandID: "C\(i)")) }
        XCTAssertEqual(sub.backPosition, 3, "a full sub-deck gives up its last key")
        XCTAssertEqual(sub.hardwareButton(at: 3)?.label, "Back")
    }
}

final class DeckOnHardwareTests: XCTestCase {
    func deck() -> Deck {
        Deck(id: "d", name: "Tracking", rows: 3, columns: 4,
             buttons: (0..<12).map { DeckButton(position: $0, label: "K\($0)") })
    }

    func testKeysKeepTheirRowAndColumnOnAWiderDevice() {
        let d = deck()
        // A 5-wide Stream Deck MK.2: key 5 starts the second row, so it shows deck position 4.
        XCTAssertEqual(d.position(forKey: 0, deviceColumns: 5), 0)
        XCTAssertEqual(d.position(forKey: 3, deviceColumns: 5), 3)
        XCTAssertNil(d.position(forKey: 4, deviceColumns: 5), "the fifth column is past the deck's edge")
        XCTAssertEqual(d.position(forKey: 5, deviceColumns: 5), 4)
        XCTAssertEqual(d.position(forKey: 14, deviceColumns: 5), nil)
        XCTAssertEqual(d.position(forKey: 13, deviceColumns: 5), 11)
        // Stream Deck +: 4 wide, 2 rows. The third row has no keys.
        XCTAssertEqual(d.position(forKey: 7, deviceColumns: 4), 7)
        // The Pedal: one row of three.
        XCTAssertEqual(d.position(forKey: 2, deviceColumns: 3), 2)
    }

    func testFitNoteNamesKeysThatDontShow() {
        let d = deck()
        XCTAssertNil(d.fitNote(deviceName: "Stream Deck MK.2", rows: 3, columns: 5))
        XCTAssertEqual(d.fitNote(deviceName: "Stream Deck +", rows: 2, columns: 4), "Stream Deck + has 2 × 4 keys, so 4 keys don't show: K8, K9, K10 and 1 more.")
    }

    func testOutlineListsEveryDeckOnceUnderItsParent() {
        let decks = [Deck(id: "home", name: "All"), Deck(id: "p1", name: "Page 1", parentID: "home"),
                     Deck(id: "p1a", name: "Inner", parentID: "p1"), Deck(id: "solo", name: "Solo"),
                     Deck(id: "orphan", name: "Orphan", parentID: "gone"),
                     Deck(id: "x", name: "X", parentID: "y"), Deck(id: "y", name: "Y", parentID: "x"),
                     Deck(id: "self", name: "Self", parentID: "self")]
        let rows = Deck.outline(decks)
        XCTAssertEqual(rows.map(\.deck.id), ["home", "p1", "p1a", "solo", "orphan", "self", "x", "y"])
        XCTAssertEqual(rows.map(\.depth), [0, 1, 2, 0, 0, 0, 0, 1])
    }
}

final class OnOffRuleTests: XCTestCase {
    func testStandardWritesOneRuleAndRoundTrips() {
        let o = StateRule.OnOff.standard("protools.loop", onLabel: "Loop on")
        XCTAssertEqual(o.rules, [StateRule(key: "protools.loop", equals: true, color: "#1F3B35", textColor: "#4FD1B5", label: "Loop on")])
        XCTAssertEqual(StateRule.OnOff(rules: o.rules), o)
    }

    func testAnOffLookAddsAFalseRuleOnlyWhenItChangesSomething() {
        var o = StateRule.OnOff.standard("logic.cycle")
        o.off = StateRule(key: "", equals: .null)
        XCTAssertEqual(o.rules.count, 1, "an empty off look writes nothing")
        o.off?.label = "Cycle off"
        XCTAssertEqual(o.rules.last, StateRule(key: "logic.cycle", equals: false, label: "Cycle off"))
        XCTAssertEqual(StateRule.OnOff(rules: o.rules)?.off?.label, "Cycle off")
        let on = StateRule(key: "a", equals: false, label: "x")
        let vOn = StateRule(key: "a", equals: true, color: "#FF0000")
        var allOn = vOn; allOn.key = "b"
        XCTAssertNil(StateRule.OnOff(rules: []))
        XCTAssertNil(StateRule.OnOff(rules: [on]), "a false rule first isn't an on/off pair")
        XCTAssertNil(StateRule.OnOff(rules: [vOn, allOn]), "two keys")
        XCTAssertNil(StateRule.OnOff(rules: [StateRule(key: "n", equals: 3)]))
    }
}

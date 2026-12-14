import XCTest
@testable import Engine

final class FirstCommandTests: XCTestCase {
    func testAppsAndChoices() {
        XCTAssertEqual(FirstCommand.apps(daws: ["com.avid.ProTools", "com.ableton.live"]), ["com.avid.ProTools", "com.apple.finder"],
                       "DAWs without safe items are left out; Finder is always offered")
        XCTAssertEqual(FirstCommand.choices(app: "com.apple.finder").map(\.menuTitle).first, "Go > Home")
        XCTAssertTrue(FirstCommand.choices(app: "com.ableton.live").isEmpty, "Live's items need its menu bar to confirm them")
    }

    func testLiveItemsComeFromItsOwnMenuBar() {
        let live = "com.ableton.live"
        let bar = [["File", "New Live Set"], ["View", "mixer"], ["View", "Browser"], ["Help", "Help View"]]
        let picks = FirstCommand.choices(app: live, menuPaths: bar)
        XCTAssertEqual(picks.map(\.path), [["View", "mixer"], ["Help", "Help View"]],
                       "only items the running app has, spelled as it spells them; Pack Overview isn't there")
        XCTAssertEqual(FirstCommand.apps(daws: [live], menus: [live: bar]), [live, "com.apple.finder"])
        XCTAssertEqual(FirstCommand.apps(daws: [live], menus: [live: [["File", "Save"]]]), ["com.apple.finder"])
        // A menu bar that's been read also trims the other apps' lists.
        XCTAssertEqual(FirstCommand.choices(app: "com.apple.logic10", menuPaths: [["Window", "Open Mixer"]]).count, 1)
        XCTAssertTrue(FirstCommand.choices(app: "com.apple.logic10", menuPaths: []).isEmpty)
    }

    func testPlaybackEngineNeedsProToolsOwnMenuBar() {
        let pt = "com.avid.ProTools"
        XCTAssertFalse(FirstCommand.choices(app: pt).map(\.menuTitle).contains { $0.hasPrefix("Setup") },
                       "not offered from the list alone")
        let picks = FirstCommand.choices(app: pt, menuPaths: [["Window", "Memory Locations"], ["Setup", "Playback Engine\u{2026}"]])
        XCTAssertEqual(picks.map(\.path), [["Window", "Memory Locations"], ["Setup", "Playback Engine\u{2026}"]],
                       "offered when the menu bar has it, with the app's own ellipsis")
    }

    func testMakesAValidTwoStepMacro() throws {
        let c = FirstCommand.choices(app: "com.apple.finder")[3]
        let cmd = FirstCommand.make(c)
        XCTAssertEqual(cmd.name, "Finder: Downloads")
        XCTAssertEqual(cmd.steps.map(\.action), ["app.activate", "menu.click"])
        for s in cmd.steps {
            let spec = try XCTUnwrap(ActionCatalog.byName[s.action])
            for p in spec.params where p.required { XCTAssertNotNil(s.json[p.key], "\(s.action) needs \(p.key)") }
        }
        XCTAssertEqual(FirstCommand.make(c, name: "My downloads").name, "My downloads")
        XCTAssertEqual(FirstCommand.make(c, name: "   ").name, "Finder: Downloads")
        XCTAssertNotEqual(FirstCommand.make(c).id, FirstCommand.make(c).id)
        // It reads back from a command file the same way.
        let again = try CommandFile.parse(CommandFile.serialize(cmd), isScript: false)
        XCTAssertEqual(again.steps.map(\.json), cmd.steps.map(\.json))
    }
}

final class FirstCommandDeckTests: XCTestCase {
    func testAFirstCommandGoesOnItsAppsDeckOrMyCommands() {
        let pt = "com.avid.ProTools"
        let c = FirstCommand.make(FirstCommand.Choice(app: pt, path: ["Window", "Memory Locations"]))
        let tracking = Deck(id: "t", name: "Tracking", rows: 1, columns: 2, app: pt, buttons: [DeckButton(position: 0, label: "Rec", commandID: "rec")])
        let placed = FirstCommand.placeOnDeck(c, decks: [tracking])
        XCTAssertEqual(placed?.id, "t", "the app's own deck, which shows when the app comes forward")
        XCTAssertEqual(placed?.button(at: 1)?.commandID, c.id)
        XCTAssertNil(FirstCommand.placeOnDeck(c, decks: [placed!]), "already there")

        // A full app deck: a new My commands deck.
        var full = tracking
        full.assign(commandID: "other", label: "Other", at: 1)
        let mine = FirstCommand.placeOnDeck(c, decks: [full])
        XCTAssertEqual(mine?.name, FirstCommand.myDeckName)
        XCTAssertEqual(mine?.button(at: 0)?.label, c.name)
        XCTAssertNotEqual(mine?.id, "t")

        // Finder has no deck: an existing My commands deck takes it.
        let finder = FirstCommand.make(FirstCommand.Choice(app: FirstCommand.finder, path: ["Go", "Home"]))
        let again = FirstCommand.placeOnDeck(finder, decks: [full, mine!])
        XCTAssertEqual(again?.id, mine?.id)
        XCTAssertEqual(again?.button(at: 1)?.commandID, finder.id)
    }
}

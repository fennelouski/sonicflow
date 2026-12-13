import XCTest
@testable import Engine

final class PackDiffTests: XCTestCase {
    func cmd(_ id: String, _ name: String, key: String = "cmd+s", perms: Bool = false) -> Command {
        Command(id: id, name: name, steps: [perms ? Step(action: "system.shell", ["command": "ls"]) : Step(action: "keys.press", ["keys": .string(key)])])
    }

    func side(_ version: String, _ commands: [Command], decks: [Deck] = [], changes: [PackManifest.Change]? = nil, fixes: [LabelFix] = []) -> PackDiff.Side {
        var m = PackManifest(id: "pt", name: "PT", version: version)
        m.changes = changes
        return PackDiff.Side(manifest: m, commands: commands, decks: decks, fixes: fixes)
    }

    func testCommandsDecksPermissionsAndNotes() {
        let old = side("1.0.0", [cmd("save", "Save"), cmd("ins-1", "Open insert 1"), cmd("bounce", "Bounce")],
                       decks: [Deck(id: "mix", name: "Mixing", buttons: [DeckButton(position: 0, label: "Save", commandID: "save")])])
        let new = side("1.2.0", [cmd("save", "Save session"), cmd("bounce", "Bounce", key: "cmd+alt+b"), cmd("zip", "Zip bounces", perms: true)],
                       decks: [Deck(id: "mix", name: "Mixing", buttons: [DeckButton(position: 0, label: "Save!", commandID: "save")]),
                               Deck(id: "edit", name: "Editing")],
                       changes: [PackManifest.Change(version: "1.2.0", notes: ["Zip bounces."]),
                                 PackManifest.Change(version: "1.1.0", notes: ["Faster bounce."]),
                                 PackManifest.Change(version: "1.0.0", notes: ["First."])],
                       fixes: [LabelFix(app: "x", from: "a", to: "b")])
        let d = PackDiff.compare(installed: old, update: new)
        XCTAssertEqual(d.added.map(\.id), ["zip"])
        XCTAssertEqual(d.removed.map(\.name), ["Open insert 1"])
        XCTAssertEqual(d.changed.map(\.id), ["bounce"], "a rename alone isn't a change")
        XCTAssertEqual(d.renamed, [PackDiff.Rename(id: "save", from: "Save", to: "Save session")])
        XCTAssertEqual(d.decksAdded.map(\.name), ["Editing"])
        XCTAssertEqual(d.decksChanged.map(\.name), ["Mixing"])
        XCTAssertEqual(d.newPermissions, ["shell"])
        XCTAssertEqual(d.newFixes, 1)
        XCTAssertEqual(d.notes.map(\.version), ["1.2.0", "1.1.0"], "only notes newer than the installed version, newest first")
        XCTAssertTrue(d.hasChanges)
        XCTAssertFalse(d.isDowngrade)
        XCTAssertEqual(d.lines.first, "1.0.0 → 1.2.0")
        XCTAssertTrue(d.lines.contains("Removed (1): Open insert 1"))
    }

    func testYourThingsThatPointAtRemovedCommands() {
        let old = side("1.0.0", [cmd("ins-1", "Open insert 1"), cmd("ins-2", "Open insert 2"), cmd("keep", "Keep")])
        let new = side("2.0.0", [cmd("ins", "Open insert"), cmd("keep", "Keep")])
        var deck = Deck(id: "mine", name: "My deck", buttons: [DeckButton(position: 2, label: "Ins 1", commandID: "ins-1#fast"),
                                                                 DeckButton(position: 3, label: "Keep", commandID: "keep")])
        deck.dials = [DeckDial(index: 0, label: "Ins", left: "ins-2")]
        let refs = PackDiff.References(
            triggers: [Trigger(input: .hotkey(KeyChord("1")), commandID: "ins-1"),
                       Trigger(input: .midi(MIDIInput(kind: .cc, number: 16, mode: .relative)), commandID: "keep", leftCommandID: "ins-2")],
            decks: [deck], myPresetCommands: ["ins-2", "keep"])
        let d = PackDiff.compare(installed: old, update: new, references: refs)
        XCTAssertEqual(d.brokenReferences, [
            "Trigger 1 runs Open insert 1, which this update removes.",
            "Trigger CC 16 (endless encoder) runs Open insert 2, which this update removes.",
            "Deck My deck, key 3 (Ins 1) runs Open insert 1, which this update removes.",
            "Deck My deck, dial 1 runs Open insert 2, which this update removes.",
            "Your presets for Open insert 2 will have no command to run.",
        ])
    }

    func testSameVersionAndDowngrade() {
        let a = side("1.0.0", [cmd("save", "Save")])
        let same = PackDiff.compare(installed: a, update: a)
        XCTAssertFalse(same.hasChanges)
        XCTAssertTrue(same.lines.contains("No commands or decks change."))
        XCTAssertTrue(PackDiff.compare(installed: side("2.0.0", []), update: a).isDowngrade)
    }
}

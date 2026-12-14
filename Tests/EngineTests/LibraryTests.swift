import XCTest
@testable import Engine

final class LibraryTests: XCTestCase {
    func makeLibrary() throws -> Library {
        let lib = Library(root: tempDir(), author: "Jeremy", macName: "Room A")
        try lib.ensureLayout()
        lib.reload()
        return lib
    }

    func testSearchInsideStepsAndScripts() throws {
        let lib = try makeLibrary()
        let bounce = Command(id: "b", name: "Bounce", steps: [
            Step(action: "keys.press", ["key": "opt+cmd+b"]),
            Step(action: "flow.if", ["condition": ["var": "x", "equals": true],
                                     "then": [["action": "menu.click", "path": ["File", "Bounce Mix…"]]], "else": []]),
        ])
        var script = Command(id: "s", name: "Print stems", steps: [])
        script.kind = .script(source: "await keys.press(\"cmd+s\");\nawait menu(\"File\", \"Bounce Mix…\");")
        _ = try lib.save(bounce); _ = try lib.save(script)
        lib.reload()
        let hits = lib.searchCode("bounce mix")
        XCTAssertEqual(hits.map(\.commandName), ["Bounce", "Print stems"])
        XCTAssertEqual(hits[0].location, "Step 3 (Click menu item)", "nested steps are found and numbered in order")
        XCTAssertEqual(hits[0].snippet, "File > Bounce Mix…", "a menu path reads as a path")
        XCTAssertEqual(hits[1].location, "Line 2")
        XCTAssertEqual(lib.searchCode("opt+cmd+b").map(\.location), ["Step 1 (Press)"])
        XCTAssertTrue(lib.searchCode("   ").isEmpty)
        XCTAssertTrue(lib.searchCode("flow.if").isEmpty, "the action name itself isn't text in the step")
    }

    func testSaveLoadAndOneFilePerCommand() throws {
        let lib = try makeLibrary()
        let c = Command(id: "C1", name: "New vocal track", app: "com.avid.ProTools", tags: ["vocals"], steps: [Step(action: "keys.press", ["key": "return"])])
        let url = try lib.save(c)
        XCTAssertEqual(url.lastPathComponent, "C1.json")
        let fresh = Library(root: lib.root); fresh.reload()
        XCTAssertEqual(fresh.command("C1"), c)
        XCTAssertEqual(fresh.allTags, ["vocals"])
    }

    func testTriggersForACommandAndShortcutConflicts() throws {
        let lib = try makeLibrary()
        let k = KeyChord("1", [.ctrl])
        try lib.saveTriggers([
            Trigger(id: "t1", input: .hotkey(k), commandID: "C1", scope: .app(bundleID: "com.avid.ProTools")),
            Trigger(id: "t2", input: .osc(address: "/x"), commandID: "C1#loud"),
            Trigger(id: "t3", input: .hotkey(k), commandID: "C2", scope: .app(bundleID: "com.apple.logic10")),
            Trigger(id: "t4", input: .hotkey(KeyChord("2", [.ctrl])), commandID: "C10"),
        ])
        lib.reload()
        XCTAssertEqual(lib.triggers(for: "C1").map(\.id), ["t1", "t2"], "presets count, C10 doesn't")
        XCTAssertEqual(lib.hotkeyConflicts(k, scope: .app(bundleID: "com.avid.ProTools")).map(\.id), ["t1"], "another app's use doesn't clash")
        XCTAssertEqual(lib.hotkeyConflicts(k).map(\.id), ["t1", "t3"], "everywhere clashes with any app")
        XCTAssertTrue(lib.hotkeyConflicts(KeyChord("3", [.ctrl])).isEmpty)
    }

    func testScriptSavesAsJSAndReplacesMacroFile() throws {
        let lib = try makeLibrary()
        var c = Command(id: "C1", name: "x")
        try lib.save(c)
        c.kind = .script(source: "log.info('hi')\n")
        try lib.save(c)
        let names = try FileManager.default.contentsOfDirectory(atPath: lib.personalURL.appendingPathComponent("commands").path)
        XCTAssertEqual(names, ["C1.js"])
        XCTAssertEqual(lib.command("C1")?.kind, .script(source: "log.info('hi')\n"))
    }

    func testPersonalOverridesTeamOnThisMac() throws {
        let lib = try makeLibrary()
        let teamDir = tempDir()
        try lib.saveTeams([TeamConfig(name: "Loser", path: teamDir.path, method: .sharedFolder, role: .editor)])
        try lib.save(Command(id: "SHARED", name: "Team version"), to: .team("Loser"))
        try lib.save(Command(id: "TEAMONLY", name: "Only team"), to: .team("Loser"))
        XCTAssertEqual(lib.command("SHARED")?.name, "Team version")
        try lib.save(Command(id: "SHARED", name: "My tweak"), to: .personal)
        XCTAssertEqual(lib.command("SHARED")?.name, "My tweak")
        XCTAssertTrue(lib.commands["SHARED"]!.overridesTeam)
        XCTAssertEqual(lib.commands["TEAMONLY"]?.layer, .team("Loser"))
    }

    func testPromoteMovesToTeam() throws {
        let lib = try makeLibrary()
        try lib.saveTeams([TeamConfig(name: "Loser", path: tempDir().path, method: .git)])
        try lib.save(Command(id: "P", name: "Print stems and upload"))
        try lib.promote(commandID: "P", toTeam: "Loser")
        XCTAssertEqual(lib.commands["P"]?.layer, .team("Loser"))
        XCTAssertFalse(FileManager.default.fileExists(atPath: lib.personalURL.appendingPathComponent("commands/P.json").path))
    }

    func testSameMillisecondSnapshotsSortNewestLast() throws {
        let dir = tempDir()
        for name in ["20261213T094700.123_01.json", "20261213T094700.123.json", "20261213T094700.124.json", "20261213T094700.123_02.json"] {
            try Data("{}".utf8).write(to: dir.appendingPathComponent(name))
        }
        XCTAssertEqual(Library.files(in: dir, ext: ["json"]).map(\.lastPathComponent),
                       ["20261213T094700.123.json", "20261213T094700.123_01.json", "20261213T094700.123_02.json", "20261213T094700.124.json"])
    }

    func testHistoryKeepsLast20AndRestores() throws {
        let lib = try makeLibrary()
        for i in 0..<25 { try lib.save(Command(id: "H", name: "v\(i)")) }
        let versions = lib.history(forCommand: "H")
        XCTAssertEqual(versions.count, 20)
        XCTAssertEqual(try CommandFile.load(versions[0]).name, "v23", "newest snapshot first")
        try lib.restore(commandID: "H", from: versions[0])
        XCTAssertEqual(lib.command("H")?.name, "v23")
        let changes = lib.recentChanges()
        XCTAssertEqual(changes.first?.author, "Jeremy")
        XCTAssertEqual(changes.first?.mac, "Room A")
    }

    func testUnchangedSaveWritesNoHistory() throws {
        let lib = try makeLibrary()
        let c = Command(id: "U", name: "same")
        try lib.save(c); try lib.save(c)
        XCTAssertTrue(lib.history(forCommand: "U").isEmpty)
    }

    func testUsedByAndUnused() throws {
        let lib = try makeLibrary()
        try lib.save(Command(id: "A", name: "Print mix"))
        try lib.save(Command(id: "B", name: "Unused one"))
        try lib.save(Command(id: "C", name: "Wrapper", steps: [Step(action: "flow.runCommand", ["command": "A"])]))
        var deck = Deck(id: "D", name: "Mix")
        deck.set(DeckButton(position: 2, label: "Print", commandID: "A"))
        try lib.save(deck)
        try lib.saveTriggers([Trigger(input: .hotkey(KeyChord("p", [.ctrl])), commandID: "A")])
        let refs = lib.usedBy("A").map(\.display)
        XCTAssertEqual(refs, ["Mix deck, button 3", "Keyboard Ctrl P", "Wrapper command"])
        XCTAssertEqual(lib.unusedCommands.map(\.id).sorted(), ["B", "C"])
    }

    func testSearchCoversCommandsDecksPresetsAndPacks() throws {
        let lib = try makeLibrary()
        try lib.save(Command(id: "A", name: "Batch bounce", app: "com.avid.ProTools", extra: ["presets": [["name": "Stems only"]]]))
        try lib.save(Command(id: "B", name: "Bounce selection to desktop"))
        try lib.save(Deck(id: "D", name: "Bounce deck"))
        let results = lib.search("bounce")
        XCTAssertEqual(Set(results.map(\.kind)), [.command, .deck, .preset])
        XCTAssertEqual(lib.search("stems").first?.kind, .preset)
        XCTAssertTrue(lib.search("zzzz").isEmpty)
    }

    func testBrokenFilesAreReportedNotFatal() throws {
        let lib = try makeLibrary()
        try "{ not json".write(to: lib.personalURL.appendingPathComponent("commands/BAD.json"), atomically: true, encoding: .utf8)
        try lib.save(Command(id: "OK", name: "fine"))
        XCTAssertNotNil(lib.command("OK"))
        XCTAssertEqual(lib.loadErrors.count, 1)
    }

    func testPackTrust() throws {
        let lib = try makeLibrary()
        let packDir = lib.personalURL.appendingPathComponent("packs/demo")
        try FileManager.default.createDirectory(at: packDir.appendingPathComponent("commands"), withIntermediateDirectories: true)
        try JSONEncoder().encode(PackManifest(id: "demo", name: "Demo")).write(to: packDir.appendingPathComponent("pack.json"))
        let c = Command(id: "S", name: "Shelly", steps: [Step(action: "system.shell", ["command": "true"])])
        try CommandFile.serialize(c).write(to: packDir.appendingPathComponent("commands/S.json"), atomically: true, encoding: .utf8)
        lib.reload()
        XCTAssertEqual(lib.commands["S"]?.layer, .pack("demo"))
        XCTAssertTrue(lib.needsReview(c))
        try lib.approve(c)
        XCTAssertFalse(lib.needsReview(c))
        XCTAssertFalse(lib.needsReview(Command(id: "S2", name: "personal")))
    }

    func testMyPresetsJoinAPackCommandAndSurviveAnUpdate() throws {
        let lib = try makeLibrary()
        let packDir = lib.personalURL.appendingPathComponent("packs/demo")
        try FileManager.default.createDirectory(at: packDir.appendingPathComponent("commands"), withIntermediateDirectories: true)
        try JSONEncoder().encode(PackManifest(id: "demo", name: "Demo")).write(to: packDir.appendingPathComponent("pack.json"))
        var c = Command(id: "VOX", name: "New vocal track", inputs: [CommandInput(key: "n", prompt: "Name")])
        c.presets = [CommandPreset(id: "bv", name: "Backing vocal", inputs: ["n": "BV"])]
        try CommandFile.serialize(c).write(to: packDir.appendingPathComponent("commands/VOX.json"), atomically: true, encoding: .utf8)
        lib.reload()

        try lib.saveMyPresets([CommandPreset(name: "Choir", inputs: ["n": "CH"]), CommandPreset(id: "bv", name: "Clash", inputs: [:])], for: "VOX")
        XCTAssertEqual(lib.command("VOX")?.presets.map(\.name), ["Backing vocal", "Choir"], "the pack's own preset wins a clash")
        XCTAssertEqual(lib.displayName("VOX#Choir"), "New vocal track: Choir")
        XCTAssertEqual(lib.myPresets["VOX"]?.count, 2)

        // A pack update rewrites the command file; your presets are kept apart and still join.
        c.name = "New vocal track (v2)"
        try CommandFile.serialize(c).write(to: packDir.appendingPathComponent("commands/VOX.json"), atomically: true, encoding: .utf8)
        let fresh = Library(root: lib.root); fresh.reload()
        XCTAssertEqual(fresh.command("VOX")?.presets.map(\.name), ["Backing vocal", "Choir"])

        // Your own commands keep presets in the command; the side file doesn't touch them.
        try lib.save(Command(id: "MINE", name: "Mine"))
        try lib.saveMyPresets([CommandPreset(name: "X", inputs: [:])], for: "MINE")
        XCTAssertTrue(lib.command("MINE")?.presets.isEmpty ?? false)

        try lib.saveMyPresets([], for: "VOX")
        XCTAssertNil(lib.myPresets["VOX"])
        XCTAssertEqual(lib.command("VOX")?.presets.map(\.name), ["Backing vocal"])
    }

    func testPinnedPresetsRiseInSearchAndSurviveAReload() throws {
        let lib = try makeLibrary()
        var c = Command(id: "VOX", name: "New vocal track", inputs: [CommandInput(key: "n", prompt: "Name")])
        c.presets = [CommandPreset(id: "bv", name: "Backing vocal", inputs: ["n": "BV"]),
                     CommandPreset(id: "lead", name: "Lead vocal", inputs: ["n": "LD"])]
        try lib.save(c)
        lib.reload()
        func score(_ ref: String) -> Int? { lib.search("vocal").first { $0.id == ref }?.score }
        let before = try XCTUnwrap(score("VOX#lead"))

        try lib.setPinned("VOX#lead", true)
        XCTAssertTrue(lib.isPinned("VOX#lead"))
        XCTAssertEqual(score("VOX#lead"), before + 5)
        XCTAssertEqual(lib.search("vocal").filter { $0.kind == .preset }.first?.id, "VOX#lead")
        XCTAssertEqual(lib.pinnedListings.map(\.id), ["VOX#lead"])
        XCTAssertEqual(lib.pinnedListings.first?.name, "New vocal track: Lead vocal")

        // A pin on a bare command isn't kept: commands have their own favourite.
        try lib.setPinned("VOX", true)
        XCTAssertEqual(lib.pinnedPresets, ["VOX#lead"])

        let fresh = Library(root: lib.root); fresh.reload()
        XCTAssertEqual(fresh.pinnedPresets, ["VOX#lead"])

        // A pin whose preset went away is kept on disk but not listed, so it comes back if the preset does.
        c.presets.removeLast(); try fresh.save(c); fresh.reload()
        XCTAssertTrue(fresh.pinnedListings.isEmpty)
        XCTAssertEqual(fresh.pinnedPresets, ["VOX#lead"])

        try fresh.setPinned("VOX#lead", false)
        XCTAssertFalse(fresh.isPinned("VOX#lead"))
    }

    func testAddIconKeepsOneFileInsideTheLibraryThatPhonesCanLoad() throws {
        let lib = try makeLibrary()
        let png = Data([0x89, 0x50, 0x4E, 0x47, 1, 2, 3])
        let name = try lib.addIcon(png, name: "Logic Pro.app")
        XCTAssertTrue(name.hasPrefix("personal/icons/logic-pro-app-"), name)
        XCTAssertTrue(name.hasSuffix(".png"))
        XCTAssertEqual(try lib.addIcon(png, name: "Logic Pro.app"), name, "the same picture gives the same file")
        XCTAssertEqual(try Data(contentsOf: lib.root.appendingPathComponent(name)), png)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: lib.iconsURL.path).count, 1)

        XCTAssertThrowsError(try lib.addIcon(Data(count: Library.iconMaxBytes + 1), name: "big"))
        XCTAssertThrowsError(try lib.addIcon(png, name: "x", ext: "svg"))
        XCTAssertEqual(try lib.addIcon(Data([1]), name: "!!!"), "personal/icons/icon-\(SHA256.hex(Data([1])).prefix(8)).png")
    }

    func testIconPickerSymbolsAreKnownAndUnique() {
        let all = SFSymbols.groups.flatMap(\.symbols)
        XCTAssertEqual(Set(all).count, all.count)
        XCTAssertEqual(all.filter { !SFSymbols.known.contains($0) }, [])
    }

    func testFindDeckByIDThenName() throws {
        let lib = try makeLibrary()
        _ = try lib.save(Deck(id: "pt-mix", name: "Mixing"))
        lib.reload()
        XCTAssertEqual(lib.findDeck("pt-mix")?.name, "Mixing")
        XCTAssertEqual(lib.findDeck(" mixing ")?.id, "pt-mix")
        XCTAssertNil(lib.findDeck("Editing"))
    }

    func testRunLogStoreRotatesAndReadsNewestFirst() throws {
        let dir = tempDir()
        let store = RunLogStore(directory: dir, maxBytes: 1000)
        for i in 0..<10 {
            store.append(RunRecord(id: "R\(i)", commandID: "C", commandName: "Cmd \(i)", app: nil, trigger: nil, dryRun: false,
                                   startedAt: Date(), finishedAt: Date(), status: .passed, steps: [], totalSteps: 1, failure: nil, messages: []))
        }
        let recent = store.recent(limit: 3)
        XCTAssertEqual(recent.first?.id, "R9")
        let rotated = try FileManager.default.contentsOfDirectory(atPath: dir.path).filter { $0.hasPrefix("runs-") }
        XCTAssertFalse(rotated.isEmpty)
    }
}

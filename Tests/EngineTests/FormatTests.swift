import XCTest
@testable import Engine

final class FormatTests: XCTestCase {
    /// The example from the PRD's command file format section.
    static let prdExample = """
    {
      "id": "01J8Z3K9Q2",
      "name": "New vocal track",
      "app": "com.avid.ProTools",
      "version": 3,
      "icon": "mic",
      "tags": ["tracking", "vocals"],
      "inputs": [
        { "key": "trackName", "type": "text", "prompt": "Track name", "default": "Lead Vox" }
      ],
      "steps": [
        { "action": "menu.click", "path": ["Track", "New..."] },
        { "action": "wait.window", "title": "New Tracks", "timeoutMs": 3000 },
        { "action": "ui.setValue", "target": { "role": "popUpButton", "label": "Track Format" }, "value": "Mono" },
        { "action": "ui.click", "target": { "role": "button", "label": "Create" } },
        { "action": "keys.type", "text": "{{trackName}}" },
        { "action": "keys.press", "key": "return" }
      ],
      "onError": "stop",
      "requires": { "appVersion": ">=2024.3" }
    }
    """

    func testParsesPRDExample() throws {
        let c = try CommandFile.parse(Self.prdExample, isScript: false)
        XCTAssertEqual(c.id, "01J8Z3K9Q2")
        XCTAssertEqual(c.name, "New vocal track")
        XCTAssertEqual(c.app, "com.avid.ProTools")
        XCTAssertEqual(c.version, 3)
        XCTAssertEqual(c.tags, ["tracking", "vocals"])
        XCTAssertEqual(c.inputs.first?.defaultValue, "Lead Vox")
        XCTAssertEqual(c.steps.count, 6)
        XCTAssertEqual(c.steps[1].timeoutMs, 3000)
        XCTAssertEqual(c.steps[2].target?.label, "Track Format")
        XCTAssertEqual(c.onError, .stop)
        XCTAssertEqual(c.requires?.appVersion, ">=2024.3")
        XCTAssertEqual(c.schemaVersion, 1)
    }

    func testUnknownFieldsSurviveRoundTrip() throws {
        var json = try JSONValue.decode(Self.prdExample).objectValue!
        json["futureField"] = ["nested": true]
        var steps = json["steps"]!.arrayValue!
        var first = steps[0].objectValue!
        first["futureStepOption"] = 42
        steps[0] = .object(first)
        json["steps"] = .array(steps)

        let c = try Command(json: .object(json))
        let text = try CommandFile.serialize(c)
        let again = try CommandFile.parse(text, isScript: false)
        XCTAssertEqual(again.extra["futureField"], ["nested": true])
        XCTAssertEqual(again.steps[0]["futureStepOption"], 42)
        XCTAssertEqual(again, c)
    }

    func testScriptFileRoundTrip() throws {
        let src = """
        /* @command
        { "id": "S1", "name": "Make track", "app": "com.avid.ProTools", "tags": ["x"] }
        */
        const pt = app("com.avid.ProTools");
        await pt.activate();
        """
        let c = try CommandFile.parse(src, isScript: true)
        XCTAssertEqual(c.name, "Make track")
        guard case .script(let body) = c.kind else { return XCTFail("not a script") }
        XCTAssertTrue(body.hasPrefix("const pt"))
        let again = try CommandFile.parse(CommandFile.serialize(c), isScript: true)
        XCTAssertEqual(again, c)
        XCTAssertEqual(CommandFile.fileName(for: c), "S1.js")
    }

    func testRejectsNewerSchema() {
        XCTAssertThrowsError(try CommandFile.parse(#"{"id":"a","name":"b","schemaVersion":99}"#, isScript: false)) { e in
            XCTAssertEqual(e as? FormatError, .unsupportedSchema(99))
        }
    }

    func testMigrationRuns() throws {
        let saved = Migrations.steps
        defer { Migrations.steps = saved }
        Migrations.steps = [{ o in o["name"] = .string((o["title"]?.stringValue ?? "") + " (migrated)") }]
        let c = try CommandFile.parse(#"{"id":"a","title":"Old","schemaVersion":1}"#, isScript: false)
        XCTAssertEqual(c.name, "Old (migrated)")
    }

    func testOnErrorForms() throws {
        let c = try CommandFile.parse(#"{"id":"a","name":"b","onError":{"run":"CLEAN"}}"#, isScript: false)
        XCTAssertEqual(c.onError, .cleanup(commandID: "CLEAN"))
        XCTAssertEqual(try CommandFile.parse(#"{"id":"a","name":"b","onError":"continue"}"#, isScript: false).onError, .continue)
    }

    func testTemplates() {
        let vars: [String: JSONValue] = ["name": "Lead Vox", "n": 3, "track": ["label": "Kick"], "list": ["a", "b"]]
        XCTAssertEqual(Template.render("Track {{name}} x{{ n }}", vars), "Track Lead Vox x3")
        XCTAssertEqual(Template.render("{{track.label}} {{list.1}}", vars), "Kick b")
        XCTAssertEqual(Template.render("{{missing}}!", vars), "!")
        XCTAssertEqual(Template.render("{{missing ?? 2}} {{name ?? x}} {{gone ?? \"Mix A\"}}", vars), "2 Lead Vox Mix A")
        XCTAssertEqual(Template.render(JSONValue.string("{{dialSteps ?? 1}}"), vars), .number(1), "a lone fallback keeps its type")
        XCTAssertEqual(Template.render(JSONValue.string("{{n ?? 1}}"), vars), vars["n"])
        XCTAssertEqual(Template.render(JSONValue.string("{{n}}"), vars), 3, "a lone placeholder keeps its type")
        XCTAssertEqual(Template.render("no braces {", vars), "no braces {")
    }

    func testVersionRequirements() {
        XCTAssertTrue(VersionRequirement.satisfies("2024.3", ">=2024.3"))
        XCTAssertTrue(VersionRequirement.satisfies("2024.10.1", ">=2024.3"))
        XCTAssertFalse(VersionRequirement.satisfies("2023.12", ">=2024.3"))
        XCTAssertTrue(VersionRequirement.satisfies("11.1", ">=11, <12"))
        XCTAssertFalse(VersionRequirement.satisfies("12.0", ">=11, <12"))
        XCTAssertTrue(VersionRequirement.satisfies("10.8.2", "10.8.2"))
    }

    func testKeyChords() {
        let k = KeyChord(parsing: "ctrl+shift+n")!
        XCTAssertEqual(k.modifiers, [.ctrl, .shift])
        XCTAssertEqual(k.key, "n")
        XCTAssertEqual(k.display, "Ctrl Shift N")
        XCTAssertEqual(KeyChord(parsing: "Ctrl N"), KeyChord("n", [.ctrl]))
        XCTAssertEqual(KeyChord(parsing: "⌘⇧S"), KeyChord("s", [.cmd, .shift]))
        // The keypad's plus key ends in the separator.
        XCTAssertEqual(KeyChord(parsing: "num+"), KeyChord("num+", []))
        XCTAssertEqual(KeyChord(parsing: "cmd+num+"), KeyChord("num+", [.cmd]))
        XCTAssertEqual(KeyChord(parsing: KeyChord("num+", [.opt]).description), KeyChord("num+", [.opt]))
        XCTAssertTrue(KeyChord(parsing: "num-")!.isPressable)
        XCTAssertFalse(KeyChord(parsing: "cmd+zz")!.isPressable, "lint catches a key with no code")
        XCTAssertEqual(KeyChord(parsing: "cmd+f5")?.display, "Cmd F5")
        XCTAssertNil(KeyChord(parsing: "cmd+"))
    }

    func testWildcard() {
        XCTAssertTrue(Wildcard.matches("Mix: *", "Mix: Song 1"))
        XCTAssertTrue(Wildcard.matches("*edit*", "Edit: Song"))
        XCTAssertFalse(Wildcard.matches("Mix: *", "Edit: Song"))
        XCTAssertTrue(Wildcard.matches("Plug-in?", "Plug-in1"))
    }

    func testFuzzy() {
        XCTAssertNotNil(FuzzyMatch.score("bnc", "Batch bounce"))
        XCTAssertNil(FuzzyMatch.score("xyz", "Batch bounce"))
        let a = FuzzyMatch.score("bounce", "Batch bounce")!
        let b = FuzzyMatch.score("bounce", "Bounce selection to desktop")!
        XCTAssertGreaterThan(b, a, "prefix matches rank first")
        XCTAssertGreaterThan(FuzzyMatch.score("nvt", "New vocal track")!, FuzzyMatch.score("nvt", "Convert tracks") ?? Int.min)
    }

    func testHashes() {
        XCTAssertEqual(SHA256.hex(Data("abc".utf8)), "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
        XCTAssertEqual(SHA256.hex(Data()), "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855")
        XCTAssertEqual(SHA1.digest(Data("abc".utf8)).map { String(format: "%02x", $0) }.joined(), "a9993e364706816aba3e25717850c26c9cd0d89d")
    }

    func testIDsAreSortableAndUnique() {
        let a = IDGenerator.make(date: Date(timeIntervalSince1970: 1_700_000_000))
        let b = IDGenerator.make(date: Date(timeIntervalSince1970: 1_800_000_000))
        XCTAssertEqual(a.count, 16)
        XCTAssertLessThan(a, b)
        XCTAssertNotEqual(IDGenerator.make(), IDGenerator.make())
    }

    func testFailureMessagesNameTheControl() {
        let e = AutomationError.elementNotFound(Target(role: "button", label: "Create"), window: "New Tracks", timeoutMs: 3000)
        XCTAssertEqual(e.userMessage, "It was looking for the Create button in the New Tracks window and didn't find it after 3 seconds.")
        XCTAssertFalse(e.suggestion.isEmpty)
        XCTAssertEqual(Target(role: "AXPopUpButton", label: "Track Format").plainDescription, "the Track Format pop-up menu")
    }

    func testStepDescriptions() throws {
        let c = try CommandFile.parse(Self.prdExample, isScript: false)
        XCTAssertEqual(c.steps.map(StepDescriber.describe), [
            "Menu. Track, New...", "Wait for window New Tracks", "Set Track Format to Mono",
            "Click button Create", "Type trackName", "Press return",
        ])
    }

    func testOSCRoundTrip() {
        let m = OSCMessage("/pb/run", [.string("01J8Z3K9Q2"), .int(7), .float(0.5), .bool(true), .blob(Data([1, 2, 3]))])
        let d = m.encoded()
        XCTAssertEqual(d.count % 4, 0)
        XCTAssertEqual(OSCMessage.decode(d), m)
        XCTAssertEqual(OSCMessage.decode(OSCMessage("/a").encoded())?.address, "/a")
        XCTAssertNil(OSCMessage.decode(Data("nope".utf8)))
    }

    func testDeckStateRules() {
        let b = DeckButton(position: 0, label: "Rec", color: "#22252A",
                           stateRules: [StateRule(key: "protools.recordArmed", equals: true, color: "#FF9B8C", label: "Armed")])
        XCTAssertEqual(b.resolved(with: [:]).color, "#22252A")
        let armed = b.resolved(with: ["protools.recordArmed": true])
        XCTAssertEqual(armed.color, "#FF9B8C")
        XCTAssertEqual(armed.label, "Armed")
        let take = DeckButton(position: 1, label: "Take {{take.number ?? 1}}",
                              stateRules: [StateRule(key: "protools.loop", equals: true, label: "Loop {{protools.tempo}}")])
        XCTAssertEqual(take.resolved(with: [:]).label, "Take 1", "a deck key fills live values, as a surface does")
        XCTAssertEqual(take.resolved(with: ["take.number": 4]).label, "Take 4")
        XCTAssertEqual(take.resolved(with: ["protools.loop": true, "protools.tempo": 120]).label, "Loop 120", "and in a rule's label")
    }

    func testTriggerScopes() {
        XCTAssertTrue(TriggerScope.global.matches(bundleID: nil, windowTitle: nil))
        XCTAssertTrue(TriggerScope.app(bundleID: "com.avid.ProTools").matches(bundleID: "com.avid.ProTools", windowTitle: "x"))
        XCTAssertTrue(TriggerScope.window(bundleID: "com.avid.ProTools", titlePattern: "Mix:*").matches(bundleID: "com.avid.ProTools", windowTitle: "Mix: Song"))
        XCTAssertFalse(TriggerScope.window(bundleID: "com.avid.ProTools", titlePattern: "Mix:*").matches(bundleID: "com.avid.ProTools", windowTitle: "Edit: Song"))
    }

    func testTriggerCodableUsesReadableShortcuts() throws {
        let t = Trigger(id: "T", input: .hotkey(KeyChord("n", [.ctrl])), commandID: "C", scope: .app(bundleID: "com.avid.ProTools"))
        let text = String(decoding: try JSONEncoder().encode(t), as: UTF8.self)
        XCTAssertTrue(text.contains("ctrl+n"), text)
        XCTAssertEqual(try JSONDecoder().decode(Trigger.self, from: Data(text.utf8)), t)
    }
}

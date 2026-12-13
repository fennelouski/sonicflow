import XCTest
@testable import Engine
import Actions

final class PresetTests: XCTestCase {
    func rec(_ v: String) -> Step { Step(action: "test.record", ["value": .string(v)]) }

    func vocal() -> Command {
        var c = Command(id: "VOX", name: "New vocal track",
                        inputs: [CommandInput(key: "trackName", prompt: "Track name"), CommandInput(key: "format", prompt: "Format", defaultValue: "Mono")],
                        steps: [rec("{{trackName}} {{format}}")])
        c.presets = [
            CommandPreset(name: "Backing vocal", inputs: ["trackName": "BV", "format": "Stereo"]),
            CommandPreset(id: "tb", name: "Talkback", inputs: ["trackName": "TB"]),
        ]
        return c
    }

    func testRefParsing() {
        XCTAssertEqual(CommandRef("VOX").commandID, "VOX")
        XCTAssertNil(CommandRef("VOX").presetKey)
        XCTAssertEqual(CommandRef("VOX#Backing vocal").presetKey, "Backing vocal")
        XCTAssertNil(CommandRef("VOX#").presetKey)
        XCTAssertEqual(CommandRef(commandID: "VOX", presetKey: "tb").string, "VOX#tb")
    }

    func testPresetRunsWithItsValuesAndName() async {
        let (engine, r, host) = makeEngine([vocal()])
        let run = await engine.run(commandID: "VOX#Backing vocal")
        XCTAssertEqual(run.status, .passed)
        XCTAssertEqual(run.commandName, "New vocal track: Backing vocal")
        XCTAssertEqual(run.commandID, "VOX")
        XCTAssertEqual(r.all, ["BV Stereo"])
        XCTAssertTrue(host.prompted.isEmpty)
    }

    func testPresetByIDAndNameIgnoringCase() async {
        let (engine, _, _) = makeEngine([vocal()])
        guard case .success(let (c, _)) = engine.resolveRef("VOX#tb") else { return XCTFail() }
        XCTAssertEqual(c.name, "New vocal track: Talkback")
        guard case .success = engine.resolveRef("VOX#talkback") else { return XCTFail("names match ignoring case") }
    }

    func testInputsThePresetLeavesOutAreAskedFor() async {
        let host = TestHost()
        host.answers["format"] = "Mono"
        let (engine, r, _) = makeEngine([vocal()], host: host)
        _ = await engine.run(commandID: "VOX#tb")
        XCTAssertEqual(r.all, ["TB Mono"])
        XCTAssertEqual(host.prompted, ["format"])
    }

    func testGivenInputsBeatThePreset() async {
        let (engine, r, _) = makeEngine([vocal()])
        _ = await engine.run(commandID: "VOX#Backing vocal", options: RunOptions(inputs: ["trackName": "Choir"]))
        XCTAssertEqual(r.all, ["Choir Stereo"])
    }

    func testMissingPresetFailsWithAPlainMessage() async {
        let (engine, r, _) = makeEngine([vocal()])
        let run = await engine.run(commandID: "VOX#Gang vocal")
        XCTAssertEqual(run.status, .failed)
        XCTAssertEqual(run.failure?.message, "New vocal track has no preset called \"Gang vocal\". It may have been renamed or deleted.")
        XCTAssertTrue(r.all.isEmpty)
    }

    func testRunCommandStepUsesPresets() async {
        let outer = Command(id: "OUT", name: "Setup", steps: [Step(action: "flow.runCommand", ["command": "VOX#tb", "inputs": ["format": "Stereo"]])])
        let (engine, r, host) = makeEngine([vocal(), outer])
        let run = await engine.run(commandID: "OUT")
        XCTAssertEqual(run.status, .passed)
        XCTAssertEqual(r.all, ["TB Stereo"])
        XCTAssertTrue(host.prompted.isEmpty)
    }

    func testPresetsSurviveSaveAndLoad() throws {
        let c = vocal()
        let data = try CommandFile.serialize(c)
        let back = try CommandFile.parse(data, isScript: false)
        XCTAssertEqual(back.presets, c.presets)
        // The starter pack's format (name and inputs, no id) still reads.
        let legacy = try Command(json: ["id": "X", "name": "x", "presets": [["name": "Stems only", "inputs": ["kind": "stems"]]]])
        XCTAssertEqual(legacy.presets, [CommandPreset(name: "Stems only", inputs: ["kind": "stems"])])
    }

    func testLibraryResolvesSearchesAndCountsPresetReferences() throws {
        let lib = Library(root: tempDir())
        try lib.ensureLayout()
        try lib.save(vocal())
        try lib.save(Deck(id: "D", name: "Tracking", buttons: [DeckButton(position: 0, label: "TB", commandID: "VOX#tb")]))
        lib.reload()
        XCTAssertEqual(lib.command("VOX#tb")?.id, "VOX")
        XCTAssertEqual(lib.displayName("VOX#tb"), "New vocal track: Talkback")
        XCTAssertEqual(lib.displayName("VOX#nope"), "New vocal track: missing preset nope")
        XCTAssertTrue(lib.resolves("VOX#Backing vocal"))
        XCTAssertFalse(lib.resolves("VOX#nope"))
        XCTAssertFalse(lib.resolves("NOPE"))
        XCTAssertEqual(lib.usedBy("VOX").count, 1, "a deck key that runs a preset counts as using the command")
        let hit = lib.search("talkback").first
        XCTAssertEqual(hit?.kind, .preset)
        XCTAssertEqual(hit?.id, "VOX#tb")
        XCTAssertEqual(hit?.title, "New vocal track: Talkback")
    }
}

final class DialRunTests: XCTestCase {
    func testDialStepsRepeatAndDefaultToOnce() async {
        let c = Command(id: "Z", name: "Zoom in", steps: [Step(action: "flow.repeat", ["times": "{{dialSteps ?? 1}}",
                                                                                         "steps": [["action": "test.record", "value": "zoom"]]])])
        var deck = Deck(id: "D", name: "Plus", rows: 2, columns: 4)
        deck.set(DeckDial(index: 0, label: "Zoom", right: "Z"))
        let (engine, r, _) = makeEngine([c])
        let action = deck.action(for: .turn(dial: 0, delta: 3), dialCount: 4)!
        _ = await engine.run(commandID: action.commandRef, options: RunOptions(inputs: action.inputs))
        XCTAssertEqual(r.all, ["zoom", "zoom", "zoom"])
        _ = await engine.run(commandID: "Z")
        XCTAssertEqual(r.all.count, 4, "run without a dial, it repeats once")
    }
}

import XCTest
@testable import Engine

final class MenuShortcutsTests: XCTestCase {
    func chord(_ c: String?, glyph: Int? = nil, key: String? = nil, _ mods: Int = 0) -> String? {
        MenuShortcuts.chord(character: c, glyph: glyph, keyName: key, modifiers: mods)?.description
    }

    func testReadsWhatMacOSReports() {
        XCTAssertEqual(chord("D"), "cmd+d")
        XCTAssertEqual(chord("N", 1 | 2), "opt+shift+cmd+n")
        XCTAssertEqual(chord("R", 8), "r", "bit 8 means no Command")
        XCTAssertEqual(chord("K", 4 | 8), "ctrl+k")
        XCTAssertEqual(chord(nil, glyph: 0x64, 0), "cmd+left")
        XCTAssertEqual(chord("", glyph: 0x17, 8), "delete")
        XCTAssertEqual(chord("\u{F704}", 8), "f1")
        XCTAssertEqual(chord("\u{F717}", 8), "f20")
        XCTAssertEqual(chord(nil, glyph: 0x6F, 8), "f1")
        XCTAssertEqual(chord(nil, glyph: 0x7A, 8), "f12")
        XCTAssertEqual(chord("\r"), "cmd+return")
        XCTAssertEqual(chord("5", key: "num5"), "cmd+num5", "the keypad's 5 isn't the one above the letters")
        XCTAssertEqual(chord("5", key: "5"), "cmd+5")
        XCTAssertEqual(chord(nil, key: "home", 8), "home")
        XCTAssertEqual(chord("⎋", 2), "opt+cmd+escape", "what Force Quit reports")
        XCTAssertEqual(chord("⌫"), "cmd+delete")
        XCTAssertNil(chord(nil))
        XCTAssertEqual(chord("F", 4 | 8 | 16).flatMap(KeyChord.init(parsing:)), KeyChord("f", [.ctrl, .fn]))
        let fill = [MenuShortcut(path: ["Window", "Fill"], key: chord("F", 4 | 8 | 16)!), MenuShortcut(path: ["Window", "Left"], key: chord("\u{F702}", 4 | 8 | 16)!)]
        XCTAssertTrue(MenuShortcuts.items(for: KeyChord("f", [.ctrl]), in: fill).isEmpty, "the Globe key makes it another shortcut")
        XCTAssertEqual(MenuShortcuts.items(for: KeyChord("left", [.ctrl]), in: fill).count, 1)
    }

    func testEveryGlyphAndCharacterIsAKeyAStepCanPress() {
        for k in Array(MenuShortcuts.glyphs.values) + Array(MenuShortcuts.special.values) { XCTAssertTrue(KeyChord(k).isPressable, k) }
    }

    let menus = [
        MenuShortcut(path: ["Track", "New Track With Duplicate Settings"], key: "cmd+d"),
        MenuShortcut(path: ["View", "Zoom In"], key: MenuShortcuts.chord(character: "+", glyph: nil, keyName: nil, modifiers: 0)!.description),
        MenuShortcut(path: ["Edit", "Delete"], key: "delete", enabled: false),
        MenuShortcut(path: ["File", "Close"], key: "cmd+w"), MenuShortcut(path: ["Window", "Close Tab"], key: "cmd+w"),
    ]

    func testFindsTheItemsAShortcutBelongsTo() {
        func titles(_ k: String) -> [String] { MenuShortcuts.items(for: KeyChord(parsing: k)!, in: menus).map(\.title) }
        XCTAssertEqual(titles("cmd+d"), ["Track > New Track With Duplicate Settings"])
        XCTAssertEqual(titles("cmd+shift+="), ["View > Zoom In"], "+ is Shift and =")
        XCTAssertEqual(titles("backspace"), ["Edit > Delete"])
        XCTAssertEqual(titles("cmd+w"), ["File > Close", "Window > Close Tab"])
        XCTAssertEqual(titles("d"), [])
    }

    func testListsWhatCommandsPress() throws {
        let macro = Command(id: "dup", name: "Duplicate track", app: "com.apple.logic10", steps: [
            Step(json: .object(["action": "keys.press", "key": "cmd+d"])),
            Step(json: .object(["action": "flow.try", "steps": .array([.object(["action": "keys.press", "key": "d"])]),
                                "catch": .array([.object(["action": "keys.press", "key": "cmd+n", "app": "com.apple.finder"])])])),
            Step(json: .object(["action": "keys.press", "key": "cmd+{{n}}"])),
        ])
        XCTAssertEqual(MenuShortcuts.pressed(by: macro).map(\.chord.description), ["cmd+d", "d", "cmd+n"])
        let text = MenuShortcuts.markdown([macro], app: "com.apple.logic10", menus: menus)
        XCTAssertTrue(text.contains("| Duplicate track | `cmd+d` | Track > New Track With Duplicate Settings |"), text)
        XCTAssertTrue(text.contains("- Duplicate track (`dup`): d"), text)
        XCTAssertFalse(text.contains("cmd+n"), "keys for another app aren't in this app's menus")
        XCTAssertTrue(text.contains("1 of 2 shortcuts are in the menus."), text)
    }

    func testADryRunSaysWhatAShortcutIsFor() async {
        let c = Command(id: "c", name: "Keys", app: "com.apple.logic10", steps: ["cmd+d", "opt+k"].map { Step(json: .object(["action": "keys.press", "key": .string($0)])) })
        let (engine, _, host) = makeEngine([c])
        var r = await engine.run(c, options: RunOptions(dryRun: true))
        XCTAssertEqual(r.steps.map(\.message), [nil, nil], "nothing is claimed when the menus can't be read")
        host.menus = menus
        r = await engine.run(c, options: RunOptions(dryRun: true))
        XCTAssertEqual(r.steps.map(\.status), [.dry, .dry])
        XCTAssertEqual(r.steps[0].message, "In Logic Pro's menus, Cmd D is Track > New Track With Duplicate Settings.")
        XCTAssertEqual(r.steps[1].message, "Opt K isn't in Logic Pro's menus, so only pressing it shows what it does.")
    }

    func testAKeyStepCanNameItsMenuItem() async {
        let step = Step(json: .object(["action": "keys.press", "key": "opt+cmd+t", "menu": .array(["Edit", "Split", "Regions at Locators"])]))
        XCTAssertEqual(MenuShortcuts.menu(of: step), ["Edit", "Split", "Regions at Locators"])
        XCTAssertEqual(MenuShortcuts.menu(of: Step(json: .object(["action": "keys.press", "key": "a", "menu": "Edit > Copy"]))), ["Edit", "Copy"])
        XCTAssertEqual(MenuShortcuts.menu(of: Step(json: .object(["action": "keys.press", "key": "a", "menu": ""]))), [])
        XCTAssertEqual(StepDescriber.describe(step), "Choose Edit > Split > Regions at Locators, or press opt+cmd+t")
        let c = Command(id: "s", name: "Split", app: "com.apple.logic10", steps: [step])
        XCTAssertTrue(MenuShortcuts.pressed(by: c).isEmpty, "the key only stands in for the menu item")
        let (engine, _, host) = makeEngine([c])
        host.menus = menus
        let r = await engine.run(c, options: RunOptions(dryRun: true))
        XCTAssertEqual(r.steps[0].message, "Chooses Edit > Split > Regions at Locators if Logic Pro has it, and presses Opt Cmd T if not.")
    }

    func testProbeReportsRoundTrip() throws {
        let p = try XCTUnwrap(Probe.named("logic-menus"))
        let r = ProbeReport(probe: p, variables: ["shortcuts": .array(try menus.map { try JSONBridge.toJSON($0) })])
        XCTAssertTrue(r.markdown().contains("- `cmd+d` Track > New Track With Duplicate Settings"))
        XCTAssertEqual(r.json.objectValue?["captures"]?.objectValue?["shortcuts"].flatMap(MenuShortcut.list), menus)
    }
}

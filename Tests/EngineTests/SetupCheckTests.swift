import XCTest
@testable import Engine

final class SetupCheckTests: XCTestCase {
    func testEnglishMenus() {
        XCTAssertEqual(SetupCheck.menusLookEnglish(app: "com.avid.ProTools", titles: ["Pro Tools", "File", "Edit", "View", "Track", "Clip", "Event", "AudioSuite"]), true)
        XCTAssertEqual(SetupCheck.menusLookEnglish(app: "com.avid.ProTools", titles: ["Pro Tools", "Ablage", "Bearbeiten", "Spur", "Clip"]), nil, "one shared word can't decide")
        // RX, whichever version: its family's ID.
        XCTAssertEqual(SetupCheck.menusLookEnglish(app: "com.izotope.RX", titles: ["File", "Edit", "View", "Modules", "Window"]), true)
        XCTAssertEqual(SetupCheck.menusLookEnglish(app: "com.izotope.RX", titles: ["Datei", "Bearbeiten", "Module", "Fenster"]), false)
        XCTAssertEqual(SetupCheck.menusLookEnglish(app: "com.avid.ProTools", titles: ["Pro Tools", "Fichier", "Piste", "Événement"]), false)
        XCTAssertNil(SetupCheck.menusLookEnglish(app: "com.example.App", titles: ["File"]))
        XCTAssertNil(SetupCheck.menusLookEnglish(app: "com.ableton.live", titles: []))
    }

    func testSummaryOfDryRuns() async {
        let ok = Command(id: "A", name: "Bounce", steps: [Step(action: "wait.time", ["ms": 1])])
        let bad = Command(id: "B", name: "Add marker", steps: [Step(action: "nope.nothing")])
        let (engine, _, _) = makeEngine([ok, bad])
        var runs = [await engine.run(ok, options: RunOptions(dryRun: true)), await engine.run(bad, options: RunOptions(dryRun: true))]
        var partly = runs[0]; partly.commandName = "Alt versions"
        partly.steps = [StepRecord(index: "1", action: "ui.click", summary: "", status: .dry, durationMs: 0, attempts: 1, message: Engine.notCheckedMessage)]
        runs.append(partly)
        var menu = runs[0]; menu.commandName = "Bounce mix"
        menu.steps = [StepRecord(index: "1", action: "menu.click", summary: "", status: .dry, durationMs: 0, attempts: 1)]
        runs.append(menu)
        let s = SetupCheck.summarize(runs)
        XCTAssertEqual(s.found, ["Bounce mix"], "a menu item was found")
        XCTAssertEqual(s.notCheckable, ["Bounce"], "a wait (or key press) alone looks for nothing")
        XCTAssertEqual(s.partlyChecked, ["Alt versions"])
        XCTAssertEqual(s.missing.map(\.name), ["Add marker"])
        XCTAssertTrue(s.missing[0].why.contains("nope.nothing"))
        XCTAssertEqual(s.headline, "1 of 4 commands found everything it needs. 1 only presses keys or does nothing a check can look for, so it isn't checked. 1 couldn't be fully checked without running it. 1 couldn't find something.")
        XCTAssertEqual(SetupCheck.summarize([]).headline, "Nothing was checked.")
    }

    func testSettingNotes() {
        let logic = SetupCheck.settingNotes(app: "com.apple.logic10", spansDisplays: nil, displays: 1)
        XCTAssertEqual(logic.count, 2, "one display: Spaces don't matter; key commands and Complete Features do")
        XCTAssertTrue(logic[0].contains("default key commands") && logic[1].contains("Complete Features"))
        XCTAssertEqual(SetupCheck.settingNotes(app: "com.apple.logic10", spansDisplays: true, displays: 2).count, 2)
        XCTAssertEqual(SetupCheck.settingNotes(app: "com.apple.logic10", spansDisplays: nil, displays: 2).count, 3, "no value means separate Spaces, the default")
        XCTAssertEqual(SetupCheck.settingNotes(app: "com.ableton.live", spansDisplays: true, displays: 1).count, 3, "Live: default shortcuts, Tab and the Computer MIDI Keyboard")
        XCTAssertEqual(SetupCheck.settingNotes(app: "com.apple.logic10", spansDisplays: false, displays: 3).count, 3)
        let logic12 = SetupCheck.settingNotes(app: "com.apple.logic10", spansDisplays: nil, displays: 1, version: "12.0.1")
        XCTAssertEqual(logic12.count, 1, "Logic 12 has every feature, so there's nothing to turn on")
        let logic11 = SetupCheck.settingNotes(app: "com.apple.logic10", spansDisplays: nil, displays: 1, version: "11.2")
        XCTAssertTrue(logic11[1].contains("Enable Complete Features") && logic11[1].contains("Simplified Mode"))
        XCTAssertTrue(SetupCheck.settingNotes(app: "com.apple.logic10", spansDisplays: nil, displays: 1, version: "10.8.1")[1].contains("Show Advanced Tools"))
        let pt = SetupCheck.settingNotes(app: "com.avid.ProTools", spansDisplays: true, displays: 1)
        XCTAssertEqual(pt.count, 1)
        XCTAssertTrue(pt[0].contains("tool tips"))
    }

    func testEveryDAWHasAGettingStartedPage() {
        let docs = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../docs").standardized
        for app in SetupCheck.englishMenus.keys {
            let page = SetupCheck.gettingStarted[app]
            XCTAssertNotNil(page, "\(app) has no getting-started page")
            if let page { XCTAssertTrue(FileManager.default.fileExists(atPath: docs.appendingPathComponent(page + ".md").path), page) }
        }
    }
}

import XCTest
@testable import Engine

final class SoundFlowScriptTests: XCTestCase {
    let script = """
    sf.ui.proTools.appActivateMainWindow();
    // sf.ui.proTools.trackShowByName() in a comment is fine
    const names = sf.ui.proTools.trackShowByName();
    sf.app.proTools.selectTracksByName({ trackNames: names });
    sf.ui.proTools.mainWindow.buttons.whoseValue.is("x").first.elementClick();
    """

    func testReportListsWhatWontRunWithLineNumbers() {
        let r = SoundFlowScript.report(script)
        XCTAssertEqual(r.count, 1, "\(r)")
        XCTAssertTrue(r[0].hasPrefix("Line 3: trackShowByName: This Pro Tools track helper"))
        XCTAssertTrue(SoundFlowScript.report("const n = sf.ui.proTools.selectedTrackNames;").isEmpty, "track names are supported now")
        XCTAssertTrue(SoundFlowScript.report("sf.app.proTools.selectTracksByName({ trackNames: ['Vox'] });").isEmpty, "the scripting SDK is supported now")
        XCTAssertEqual(SoundFlowScript.report("const t = sf.app.proTools.tracks.invalidate().allItems;").count, 1)
        XCTAssertTrue(SoundFlowScript.report("w.popupButtons.whoseValue.endsWith(' Samples').first;").isEmpty, "whoseValue is supported now")
        XCTAssertTrue(SoundFlowScript.report("sf.ui.proTools.menuClick({ menuPath: ['File', 'Save'] });").isEmpty)
        XCTAssertEqual(SoundFlowScript.report("w.groups.first.buttons.whoseTitle.is('Solo').first.elementClick();").count, 1)
        XCTAssertTrue(SoundFlowScript.report("w.groups.whoseTitle.is('Bass').first.buttons.whoseTitle.is('Solo').first;").isEmpty)
        let run = SoundFlowScript.report("sf.soundflow.runCommand({ commandId: 'user:ckxyz:abc' });")
        XCTAssertEqual(run.count, 1)
        XCTAssertTrue(run[0].contains("SonicFlow command"), run[0])
    }

    func testSDKCallsAreCheckedAgainstAvidsCommands() {
        let forum = """
        const path = sf.app.proTools.getSessionPath().sessionPath.path;
        sf.app.proTools.selectAllClipsOnTrack();
        sf.app.proTools.exportClipsAsFiles({ filePath: path, format: 'WAV' });
        sf.app.proTools.invalidate();
        const all = sf.app.proTools.memoryLocations.allItems;
        sf.app.proTools.renameTrack({ oldName: 'A', newName: 'B' });
        sf.app.proTools.makeCoffee();
        """
        let r = SoundFlowScript.report(forum)
        XCTAssertEqual(r.count, 3, "\(r)")
        XCTAssertTrue(r[0].hasPrefix("Line 5:") && r[0].contains("getMemoryLocations"), r[0])
        XCTAssertTrue(r[1].hasPrefix("Line 6:") && r[1].contains("renameTargetTrack"), r[1])
        XCTAssertTrue(r[2].hasPrefix("Line 7:") && r[2].contains("makeCoffee"), r[2])
    }

    func testScriptLayerKnowsTheSameSDKHelpers() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../ScriptAPI/SoundFlowCompat.swift")
        let js = try String(contentsOf: url, encoding: .utf8)
        for (name, advice) in PTSL.soundFlowHelpers {
            let quoted = advice.map { "\"\($0)\"" } ?? "null"
            XCTAssertTrue(js.contains("  \(name): \(quoted),"), "\(name) differs in SoundFlowCompat.swift")
        }
    }

    func testImportFindsTheAppAndKeepsTheSource() throws {
        XCTAssertEqual(SoundFlowScript.app(of: "sf.ui.logic.appActivate();"), "com.apple.logic10")
        XCTAssertEqual(SoundFlowScript.app(of: #"var a = sf.ui.app("com.izotope.RX11");"#), "com.izotope.RX11")
        XCTAssertEqual(SoundFlowScript.app(of: "sf.ui.izotope.appActivateMainWindow();"), "com.izotope.RX")
        XCTAssertNil(SoundFlowScript.app(of: "sf.keyboard.press({ keys: 'cmd+s' });"))
        let (c, notes) = SoundFlowScript.importScript("  \(script)\n\n", name: "Select and go")
        XCTAssertEqual(c.app, "com.avid.ProTools")
        XCTAssertEqual(c.tags, ["imported", "soundflow"])
        XCTAssertEqual(notes.count, 1)
        guard case .script(let src) = c.kind else { return XCTFail() }
        XCTAssertTrue(src.hasPrefix("sf.ui.proTools.appActivateMainWindow();"))
        let round = try CommandFile.parse(CommandFile.serialize(c), isScript: true)
        XCTAssertEqual(round.kind, c.kind)
    }

    func testLooksLikeSoundFlowAndPermissions() {
        XCTAssertTrue(SoundFlowScript.looksLikeSoundFlow("sf.wait({ intervalMs: 100 })"))
        XCTAssertFalse(SoundFlowScript.looksLikeSoundFlow("await keys.press('cmd+s')"))
        let shell = Command(name: "x", kind: .script(source: "sf.system.exec({ commandLine: 'ls' });"))
        XCTAssertEqual(shell.sensitivePermissions, ["shell"])
        let osa = Command(name: "y", kind: .script(source: "sf.system.execAppleScript({ script: 'beep' });"))
        XCTAssertEqual(osa.sensitivePermissions, ["appleScript"])
    }
}

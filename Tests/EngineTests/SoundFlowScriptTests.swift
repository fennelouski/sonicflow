import XCTest
@testable import Engine

final class SoundFlowScriptTests: XCTestCase {
    let script = """
    sf.ui.proTools.appActivateMainWindow();
    // sf.ui.proTools.selectedTrackNames in a comment is fine
    const names = sf.ui.proTools.selectedTrackNames;
    sf.app.proTools.selectTracksByName({ trackNames: names });
    sf.ui.proTools.mainWindow.buttons.whoseValue.is("x").first.elementClick();
    """

    func testReportListsWhatWontRunWithLineNumbers() {
        let r = SoundFlowScript.report(script)
        XCTAssertEqual(r.count, 3, "\(r)")
        XCTAssertTrue(r[0].hasPrefix("Line 3: selectedTrackNames: Pro Tools track helpers"))
        XCTAssertTrue(r[1].hasPrefix("Line 4: sf.app.proTools"))
        XCTAssertTrue(r[2].hasPrefix("Line 5: whoseValue"))
        XCTAssertTrue(SoundFlowScript.report("sf.ui.proTools.menuClick({ menuPath: ['File', 'Save'] });").isEmpty)
        let run = SoundFlowScript.report("sf.soundflow.runCommand({ commandId: 'user:ckxyz:abc' });")
        XCTAssertEqual(run.count, 1)
        XCTAssertTrue(run[0].contains("SonicFlow command"), run[0])
    }

    func testImportFindsTheAppAndKeepsTheSource() throws {
        XCTAssertEqual(SoundFlowScript.app(of: "sf.ui.logic.appActivate();"), "com.apple.logic10")
        XCTAssertEqual(SoundFlowScript.app(of: #"var a = sf.ui.app("com.izotope.RX11");"#), "com.izotope.RX11")
        XCTAssertNil(SoundFlowScript.app(of: "sf.keyboard.press({ keys: 'cmd+s' });"))
        let (c, notes) = SoundFlowScript.importScript("  \(script)\n\n", name: "Select and go")
        XCTAssertEqual(c.app, "com.avid.ProTools")
        XCTAssertEqual(c.tags, ["imported", "soundflow"])
        XCTAssertEqual(notes.count, 3)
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

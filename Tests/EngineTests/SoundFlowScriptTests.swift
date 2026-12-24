import XCTest
@testable import Engine

final class SoundFlowScriptTests: XCTestCase {
    let script = """
    sf.ui.proTools.appActivateMainWindow();
    // sf.ui.proTools.colorsSelect() in a comment is fine
    const names = sf.ui.proTools.colorsSelect();
    sf.app.proTools.selectTracksByName({ trackNames: names });
    sf.ui.proTools.mainWindow.buttons.whoseValue.is("x").first.elementClick();
    """

    func testReportListsWhatWontRunWithLineNumbers() {
        let r = SoundFlowScript.report(script)
        XCTAssertEqual(r.count, 1, "\(r)")
        XCTAssertTrue(r[0].hasPrefix("Line 3: colorsSelect: This Pro Tools helper"))
        XCTAssertTrue(SoundFlowScript.report("const n = sf.ui.proTools.selectedTrackNames;").isEmpty, "track names are supported now")
        XCTAssertTrue(SoundFlowScript.report("sf.app.proTools.selectTracksByName({ trackNames: ['Vox'] });").isEmpty, "the scripting SDK is supported now")
        XCTAssertTrue(SoundFlowScript.report("const t = sf.app.proTools.tracks.invalidate().allItems;").isEmpty, "tracks are supported now")
        XCTAssertEqual(SoundFlowScript.report("sf.ui.proTools.trackMakeCoffee({ names: [] });"),
                       ["Line 1: sf.ui.proTools.trackMakeCoffee isn't supported yet. Use menuClick, a window lookup or a keyboard step instead."])
        XCTAssertTrue(SoundFlowScript.report("w.popupButtons.whoseValue.endsWith(' Samples').first;").isEmpty, "whoseValue is supported now")
        XCTAssertTrue(SoundFlowScript.report("sf.ui.proTools.menuClick({ menuPath: ['File', 'Save'] });").isEmpty)
        XCTAssertTrue(SoundFlowScript.report("sf.file.delete({ path: 'a' }); sf.file.copyToClipboard({ path: 'b' });").isEmpty)
        XCTAssertEqual(SoundFlowScript.report("sf.file.readXml({ path: 'a' });").count, 1)
        XCTAssertTrue(SoundFlowScript.report("w.groups.first.buttons.whoseTitle.is('Solo').first.elementClick();").isEmpty)
        XCTAssertTrue(SoundFlowScript.report("w.groups.whoseTitle.is('Bass').first.buttons.whoseTitle.is('Solo').first;").isEmpty)
        XCTAssertEqual(SoundFlowScript.report("track.trackSetMute({ targetValue: 'Toggle' }); track.trackPolish({ shine: 11 });"),
                       ["Line 1: trackPolish isn't supported yet. Click or set the control itself instead."])
        XCTAssertEqual(SoundFlowScript.report("const p = sf.mouse.getPosition().position; sf.mouse.wiggle();"), ["Line 1: sf.mouse.wiggle isn't supported yet."])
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
        XCTAssertEqual(r.count, 1, "\(r)")
        XCTAssertTrue(r[0].hasPrefix("Line 7:") && r[0].contains("makeCoffee"), r[0])
    }

    func testScriptLayerKnowsTheSameSDKHelpers() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../ScriptAPI/SoundFlowCompat.swift")
        let js = try String(contentsOf: url, encoding: .utf8)
        let table = try XCTUnwrap(js.components(separatedBy: "const __sdkHelpers = {\n").last?.components(separatedBy: "\n};").first)
        XCTAssertEqual(Set(names(in: table, #"(?m)^  (\w+): \(\) =>"#)), PTSL.soundFlowHelpers)
        // The import's list of what runs on sf.ui.proTools is what the script layer has.
        var has: Set<String> = ["app", "bundleID"]
        for type in ["SfNode", "SfApp", "SfProTools"] {
            let body = try XCTUnwrap(js.range(of: "(?m)^class \(type)\\b", options: .regularExpression).map { js[$0.upperBound...] }?.components(separatedBy: "\n}\n").first)
            has.formUnion(names(in: body, #"(?m)^  (?:get )?([a-z]\w*)\("#).filter { $0 != "constructor" })
        }
        let roles = try XCTUnwrap(js.components(separatedBy: "const __roles = {").last?.components(separatedBy: "};").first)
        has.formUnion(names(in: roles, #"(\w+): (?:"|null)"#))
        var calls = Set<String>()
        for type in ["SfElement", "SfWindow", "SfAudioSuiteWindow", "SfTrack"] {
            let body = try XCTUnwrap(js.range(of: "(?m)^class \(type)\\b", options: .regularExpression).map { js[$0.upperBound...] }?.components(separatedBy: "\n}\n").first)
            calls.formUnion(names(in: body, #"(?m)^  ([a-z]\w*)\("#).filter { !["constructor"].contains($0) })
        }
        XCTAssertEqual(SoundFlowScript.controlCalls, calls)
        let sf = try XCTUnwrap(js.components(separatedBy: "\nconst sf = {\n").last?.components(separatedBy: "\n};").first)
        for (part, known) in SoundFlowScript.partCalls {
            let line = try XCTUnwrap(sf.components(separatedBy: "\n  \(part): {").dropFirst().first)
            let body = line.hasPrefix("\n") ? line.components(separatedBy: "\n  },").first! : line.components(separatedBy: "\n").first!
            let found = line.hasPrefix("\n") ? names(in: body, #"(?m)^    (\w+): "#) : names(in: body, #"(\w+): \("#)
            XCTAssertEqual(Set(found), known, "sf.\(part)")
        }
        XCTAssertEqual(has.subtracting(SoundFlowScript.proToolsNames), [], "add these to proToolsNames")
        XCTAssertEqual(SoundFlowScript.proToolsNames.subtracting(has), [], "these aren't in SoundFlowCompat.swift")
    }

    private func names(in text: String, _ pattern: String) -> [String] {
        let re = try! NSRegularExpression(pattern: pattern)
        return re.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { Range($0.range(at: 1), in: text).map { String(text[$0]) } }
    }

    /// Scripts in the shape people post on SoundFlow's forum in 2024 to 2026: every call they make runs.
    func testCurrentForumScriptsImportClean() {
        let scripts = ["""
        const tracks = sf.app.proTools.tracks.invalidate().allItems;
        const hidden = tracks.filter(t => t.isHidden).map(t => t.name);
        const counter = sf.app.proTools.getMainCounterFormat().currentSetting;
        const { inTime, outTime } = sf.app.proTools.getTimelineSelection();
        sf.app.proTools.setMainCounterFormat({ value: "TimeCode" });
        sf.app.proTools.clearSpecial({ automationData: "AllAutomation" });
        sf.app.proTools.setTimelineSelection({ inTime, outTime });
        sf.app.proTools.setTrackHiddenState({ trackNames: hidden, enabled: true });
        """, """
        const folder = sf.interaction.selectFolder({ prompt: `Select Folder` }).path;
        const paths = sf.file.directoryGetFiles({ path: folder, searchPattern: '*.wav', isRecursive: true }).paths;
        sf.app.proTools.importAudio({ sourcePaths: paths, audioFileHandling: 'AddAudio', location: 'SessionStart', destination: 'NewTrack' }, "Import failed.");
        """, """
        const folders = sf.app.proTools.tracks.invalidate().allItems.filter(t => t.type.endsWith('Folder'));
        sf.app.proTools.setTrackOpenState({ trackNames: folders.map(t => t.name), enabled: folders.filter(t => t.isOpen).length === 0 });
        if (sf.ui.proTools.isPlaying) sf.ui.proTools.trackShowByName({ names: ['Vox'] });
        """]
        for s in scripts { XCTAssertEqual(SoundFlowScript.report(s), []) }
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
        XCTAssertEqual(Command(name: "v", kind: .script(source: "__osa('beep');")).sensitivePermissions, ["appleScript"], "the pickers' own helper")
        let write = Command(name: "z", kind: .script(source: "sf.file.writeJson({ path: 'a', json: 1 });"))
        XCTAssertEqual(write.sensitivePermissions, ["files"])
        XCTAssertEqual(Command(name: "t", steps: [Step(action: "files.trash", ["path": "a"])]).sensitivePermissions, ["files"])
        XCTAssertEqual(Command(name: "w", steps: [Step(action: "files.writeText", ["path": "a", "text": "b"])]).sensitivePermissions, ["files"])
    }
}

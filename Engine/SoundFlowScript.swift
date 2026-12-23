import Foundation

/// Bringing SoundFlow scripts across. The JavaScript layer that runs them is in ScriptAPI/SoundFlowCompat.swift.
public enum SoundFlowScript {
    /// Calls SonicFlow can't run yet, with what to do instead. Scripts that use one fail with this advice,
    /// and `report` lists them before the script is saved.
    public static let missing: [String: String] = {
        let ptOther = "This Pro Tools helper isn't supported yet. Use menuClick, a window lookup or a keyboard step instead."
        var m: [String: String] = [:]
        m["trackOpenPlugin"] = "trackOpenPlugin isn't a SoundFlow call. Open a plug-in with trackInsertToggleShow({ insertNumber }), or the Pro Tools starter's Open insert command."
        for n in ["audioSuiteSetOptions", "colorsSelect"] { m[n] = ptOther }
        return m
    }()

    /// Everything on sf.ui.proTools that runs. SoundFlowScriptTests checks it against SoundFlowCompat.swift.
    static let proToolsNames: Set<String> = [
        "app", "appActivate", "appActivateMainWindow", "appEnsureIsRunning", "appEnsureIsRunningAndActive", "appWaitForActive",
        "audioSuiteOpenPlugin", "bundleID", "buttons", "checkBoxes", "children", "childrenByRole", "clipDoForEachClip",
        "clipDoForEachClipInTrack", "clipDoForEachSelectedClip", "comboBoxes", "confirmationButtonDialog", "confirmationDialog",
        "dialogWaitForManual", "editModeSet", "faders", "firstAudioSuiteWindow", "floatingWindows", "focusedWindow",
        "getAudioSuiteWindow", "getCurrentTimecode", "getFirstOf", "getFirstWithDescription", "getFirstWithDescriptionContaining",
        "getFirstWithLabel", "getFirstWithTitle", "getFirstWithTitleContaining", "getFloatingWindowWithTitle",
        "getFloatingWindowWithTitleStartingWith", "getMenuItem", "getWindowWithTitleStartingWith", "gridSet", "groups",
        "invalidate", "isPlaying", "isRunning", "mainCounterDoWithValue", "mainCounterSetValue", "mainWindow",
        "memoryLocationsCreate", "memoryLocationsEnsureWindow", "memoryLocationsGoto", "memoryLocationsGotoDelta",
        "memoryLocationsShowWindow", "memoryLocationsWindow", "menuClick", "menuItems", "newMemoryLocationDialog", "nudgeSet",
        "popupButtons", "radioButtons", "radioGroups", "refreshMenuItems", "scrollAreas", "scrollBars", "selectedTrack",
        "selectedTrackCount", "selectedTrackHeaders", "selectedTrackNames", "selectedTracks", "selectionDoStartAndEndOfSelection",
        "selectionGet", "selectionGetInSamples", "selectionGetInfo", "selectionSet", "selectionSetInSamples",
        "selectionSetTimecode", "sfx", "sheets", "sliders", "splitGroups", "tabGroups", "tables", "textAreas", "textFields",
        "toolsSelect", "trackDeselectAll", "trackGetByName", "trackGetSelectedTracks", "trackGetVisibleTracks", "trackNames",
        "trackSelectByName", "trackSetMuteByName", "trackSetSoloByName", "trackShowByName", "trackVisibilityHideSelected",
        "visibleTrackHeaders", "visibleTrackNames", "waitForNoModals", "windows",
    ]

    /// Things in a script that won't run, one line each, with line numbers. Empty when everything is covered.
    public static func report(_ source: String) -> [String] {
        var out: [String] = []
        let extra: [(String, String)] = [
            (#"menuSelector"#, "popupMenuSelect with menuSelector isn't supported yet. Pass a menuPath."),
            (#"sf\.file\.(readLines|readXml|delete|copyToClipboard)\b"#,
             "This file call isn't supported yet. Use sf.system.exec with a shell command."),
            (#"sf\.midi\.|sf\.osc\."#, "SoundFlow's MIDI and OSC calls aren't supported. Use SonicFlow's midi and osc script functions."),
            (#"\.(buttons|checkBoxes|comboBoxes|popupButtons|radioButtons|sliders|textFields|textAreas|groups|tables|scrollAreas|children|splitGroups|tabGroups)\.first\.(buttons|checkBoxes|comboBoxes|popupButtons|radioButtons|sliders|textFields|textAreas|groups|tables|scrollAreas|children|splitGroups|tabGroups|getFirst|childrenByRole)"#,
             "This looks inside a control found without a title. Filter it with whoseTitle or whoseDescription first, so SonicFlow knows which one."),
            (#"sf\.surfaces\.get"#, "sf.surfaces.get names a SoundFlow surface. After saving, change it to your SonicFlow surface's ID; the part after the last colon is used. setState keys become surface.<id>.<key>, for labels to show."),
            (#"sf\.devices\.mobile"#, "Phones go by the name they were paired with in SonicFlow, not SoundFlow's device ID. After saving, check the name."),
            (#"sf\.soundflow\.runCommand"#, "runCommand names a SoundFlow command ID. After saving, change it to the ID of the SonicFlow command it should run."),
        ]
        for (i, line) in source.components(separatedBy: "\n").enumerated() {
            let code = line.components(separatedBy: "//").first ?? line
            var notes: [String] = []
            for (name, why) in missing.sorted(by: { $0.key < $1.key })
            where code.range(of: "\\.\(name)\\b", options: .regularExpression) != nil && !notes.contains(why) {
                notes.append("\(name): \(why)")
            }
            for (pattern, why) in extra where code.range(of: pattern, options: .regularExpression) != nil { notes.append(why) }
            // sf.app.proTools.<name>: an SDK command SonicFlow knows runs; anything else is named here.
            for name in sdkCalls(code) { if let why = PTSL.soundFlowCallProblem(name), !notes.contains(why) { notes.append(why) } }
            for name in names(after: #"sf\.ui\.proTools"#, in: code) where !proToolsNames.contains(name) && missing[name] == nil {
                notes.append("sf.ui.proTools.\(name) isn't supported yet. Use menuClick, a window lookup or a keyboard step instead.")
            }
            out += notes.map { "Line \(i + 1): \($0)" }
        }
        return out
    }

    /// The names after sf.app.proTools. on a line, in order, each once.
    static func sdkCalls(_ code: String) -> [String] { names(after: #"sf\.app\.proTools"#, in: code) }

    static func names(after prefix: String, in code: String) -> [String] {
        guard let re = try? NSRegularExpression(pattern: prefix + #"\.([A-Za-z_][A-Za-z0-9_]*)"#) else { return [] }
        var out: [String] = []
        for m in re.matches(in: code, range: NSRange(code.startIndex..., in: code)) {
            if let r = Range(m.range(at: 1), in: code), !out.contains(String(code[r])) { out.append(String(code[r])) }
        }
        return out
    }

    /// True when a script looks like it was written for SoundFlow.
    public static func looksLikeSoundFlow(_ source: String) -> Bool {
        source.range(of: #"\bsf\.(ui|keyboard|wait|soundflow|interaction|system)\b"#, options: .regularExpression) != nil
    }

    /// Bundle ID a script drives, from its first sf.ui.<app> or sf.ui.app("…").
    public static func app(of source: String) -> String? {
        let named = ["proTools": "com.avid.ProTools", "logic": "com.apple.logic10", "abletonLive": "com.ableton.live", "finder": "com.apple.finder",
                     "izotope": "com.izotope.RX"]
        guard let r = source.range(of: #"sf\.ui\.(proTools|logic|abletonLive|finder|izotope|app\(\s*["'][^"']+["'])"#, options: .regularExpression) else { return nil }
        let m = String(source[r])
        if let q = m.firstIndex(where: { $0 == "\"" || $0 == "'" }) { return String(m[m.index(after: q)...].dropLast()) }
        return named[String(m.dropFirst("sf.ui.".count))]
    }

    /// A script command made from a SoundFlow script, plus what won't run yet.
    public static func importScript(_ source: String, name: String) -> (command: Command, notes: [String]) {
        let body = source.trimmingCharacters(in: .whitespacesAndNewlines)
        let command = Command(name: name, app: app(of: body), tags: ["imported", "soundflow"],
                              summary: "Imported from SoundFlow.", kind: .script(source: body + "\n"))
        return (command, report(body))
    }
}

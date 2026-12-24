import Foundation

/// Recipes for the first real-Mac pass: each opens one part of a DAW, records what it shows with `ui.dump` and
/// `menu.list`, and closes it again, so the questions the packs leave open (menu titles, control names, what a
/// pop-up holds) can be answered from a report rather than by hand. `sonicflow-cli probe` runs them.
/// They only open, read and close: none changes a session.
public struct Probe: Identifiable, Sendable {
    public var id: String
    public var title: String
    public var app: String
    /// What the report answers, for the person reading it.
    public var answers: [String]
    public var steps: [Step]

    /// The probe as a command the engine can run.
    public var command: Command {
        Command(id: "probe-" + id, name: "Probe: " + title, app: app, steps: steps, onError: .continue)
    }

    static func make(_ id: String, _ title: String, _ app: String, _ answers: [String], _ json: String) -> Probe {
        // Steps name the app, so the run log says which one, and a probe works whatever its command's app is.
        let steps = ((try? JSONValue.decode(json))?.arrayValue ?? []).map { v -> Step in
            var o = v.objectValue ?? [:]
            if o["app"] == nil, let a = o["action"]?.stringValue, ["app.activate", "menu.list", "menu.click", "ui.dump", "wait.window"].contains(a) { o["app"] = .string(app) }
            return Step(json: .object(o))
        }
        return Probe(id: id, title: title, app: app, answers: answers, steps: steps)
    }

    static let pt = "com.avid.ProTools", logic = "com.apple.logic10", live = "com.ableton.live", rx = "com.izotope.RX"

    public static let all: [Probe] = [
        make("pt-menus", "Pro Tools menu titles", pt, [
            "The exact titles of Window > Pro Tools Search, Setup > Playback Engine and the AudioSuite categories.",
            "Every menu path the Pro Tools starter uses, for `sonicflow-cli compatibility`."], """
            [{"action": "app.activate"},
             {"action": "menu.list", "saveAs": "menus"},
             {"action": "menu.list", "shortcuts": true, "saveAs": "shortcuts"},
             {"action": "menu.list", "path": ["Window", "Configurations"], "saveAs": "windowConfigurations"}]
            """),
        make("pt-search", "Pro Tools Search pop-up", pt, [
            "What the Pro Tools Search pop-up is in Accessibility, and whether the first result is highlighted.",
            "How the results list an AudioSuite plug-in."], """
            [{"action": "app.activate"},
             {"action": "flow.try", "steps": [{"action": "menu.click", "path": ["Window", "Pro Tools Search"]}],
              "catch": [{"action": "keys.press", "key": "ctrl+shift+s"}]},
             {"action": "wait.time", "ms": 600},
             {"action": "keys.type", "text": "Normalize"},
             {"action": "wait.time", "ms": 800},
             {"action": "ui.dump", "window": "*", "depth": 8, "saveAs": "searchWindows"},
             {"action": "keys.press", "key": "escape"}]
            """),
        make("pt-playback-engine", "Pro Tools Playback Engine", pt, [
            "The H/W Buffer Size pop-up's name and its item titles, such as 1024 Samples, for Buffer size."], """
            [{"action": "app.activate"},
             {"action": "menu.click", "path": ["Setup", "Playback Engine..."]},
             {"action": "wait.window", "title": "Playback Engine", "timeoutMs": 4000},
             {"action": "ui.dump", "window": "Playback Engine", "depth": 8, "saveAs": "playbackEngine"},
             {"action": "flow.try", "steps": [{"action": "ui.click", "target": {"role": "button", "label": "Cancel", "window": "Playback Engine"}}],
              "catch": [{"action": "keys.press", "key": "escape"}]}]
            """),
        make("pt-edit-window", "Pro Tools Edit window", pt, [
            "The counters and the selection Start, End and Length fields, for selection and counter helpers.",
            "Track headers and the Track List, for For each selected clip and track lists.",
            "The Grid/Nudge cluster: its Grid Value and Nudge value pop-ups and the nudge field, for Set nudge."], """
            [{"action": "app.activate"},
             {"action": "ui.dump", "window": "Edit: *", "depth": 7, "limit": 4000, "saveAs": "editWindow"}]
            """),
        make("pt-freeze-commit", "Pro Tools Freeze and Commit", pt, [
            "The Track menu's titles, such as Freeze, Unfreeze and Commit..., for Freeze and Commit.",
            "The Commit Tracks window's pop-ups and checkboxes, for a Commit command with settings. It opens only from Commit..., which asks first, and closes with Cancel.",
            "What right-clicking a track name and insert A offer, such as Commit Up To This Insert and Freeze Up To This Insert."], """
            [{"action": "app.activate"},
             {"action": "menu.list", "path": ["Track"], "saveAs": "trackMenu"},
             {"action": "flow.try", "steps": [
                {"action": "menu.click", "path": ["Track", "Commit..."]},
                {"action": "wait.window", "title": "Commit*", "timeoutMs": 4000},
                {"action": "ui.dump", "window": "Commit*", "depth": 8, "saveAs": "commitWindow"},
                {"action": "flow.try", "steps": [{"action": "ui.click", "target": {"role": "button", "label": "Cancel", "window": "Commit*"}}],
                 "catch": [{"action": "keys.press", "key": "escape"}]}]},
             {"action": "flow.try", "steps": [
                {"action": "ui.rightClick", "app": "com.avid.ProTools", "target": {"role": "popUpButton", "window": "Edit: *", "within": "* - * Track"}},
                {"action": "wait.time", "ms": 500},
                {"action": "ui.dump", "app": "com.avid.ProTools", "window": "@menu", "depth": 3, "saveAs": "trackNameMenu"},
                {"action": "keys.press", "key": "escape"}]},
             {"action": "flow.try", "steps": [
                {"action": "ui.rightClick", "app": "com.avid.ProTools", "target": {"role": "button", "label": "Insert Assignment A", "window": "Edit: *", "within": "* - * Track"}},
                {"action": "wait.time", "ms": 500},
                {"action": "ui.dump", "app": "com.avid.ProTools", "window": "@menu", "depth": 3, "saveAs": "insertMenu"},
                {"action": "keys.press", "key": "escape"}]}]
            """),
        make("pt-memory-locations", "Pro Tools Memory Locations", pt, [
            "The Memory Locations window's tables, column titles and rows, for Refresh markers and the Markers deck.",
            "Whether Read table finds the header and the rows as one table."], """
            [{"action": "app.activate"},
             {"action": "flow.try", "steps": [{"action": "wait.window", "title": "Memory Locations", "timeoutMs": 300}],
              "catch": [{"action": "menu.click", "path": ["Window", "Memory Locations"]},
                        {"action": "wait.window", "title": "Memory Locations", "timeoutMs": 4000}]},
             {"action": "ui.dump", "window": "Memory Locations", "depth": 8, "limit": 3000, "saveAs": "memoryLocationsWindow"},
             {"action": "flow.try", "steps": [{"action": "ui.table", "app": "com.avid.ProTools", "target": {"role": "table", "label": "Memory Locations", "window": "Memory Locations"}, "saveAs": "memoryLocationsTable"}]},
             {"action": "flow.try", "steps": [{"action": "window.close", "app": "com.avid.ProTools", "title": "Memory Locations"}]}]
            """),
        make("pt-mix-window", "Pro Tools Mix window", pt, [
            "Insert and send buttons on a track, for Insert plug-in and copying inserts and sends."], """
            [{"action": "app.activate"},
             {"action": "ui.dump", "window": "Mix: *", "depth": 7, "limit": 4000, "saveAs": "mixWindow"}]
            """),
        make("logic-menus", "Logic Pro menu titles", logic, [
            "Mix > Search and Add Plug-in's title, and every menu path the Logic Pro starter uses."], """
            [{"action": "app.activate"},
             {"action": "menu.list", "saveAs": "menus"},
             {"action": "menu.list", "shortcuts": true, "saveAs": "shortcuts"}]
            """),
        make("logic-audio-settings", "Logic Pro audio settings", logic, [
            "Settings > Audio > Devices: the I/O Buffer Size pop-up and whether changing it needs Apply."], """
            [{"action": "app.activate"},
             {"action": "menu.click", "path": ["Logic Pro", "Settings", "Audio..."]},
             {"action": "wait.time", "ms": 1200},
             {"action": "ui.dump", "window": "Settings", "depth": 9, "saveAs": "settingsWindows"},
             {"action": "keys.press", "key": "cmd+w"}]
            """),
        make("logic-inspector", "Logic Pro inspector and track header", logic, [
            "The inspector channel strip's Setting pop-up: its role and name, for recalling a channel strip setting by name. Show the inspector (I) first.",
            "The track header's role and name, and in Logic 13 its right-click menu's save-as-patch item. Have a track named Audio 1."], """
            [{"action": "app.activate"},
             {"action": "ui.dump", "window": "*", "depth": 10, "limit": 4000, "saveAs": "mainWindow"},
             {"action": "flow.try", "steps": [
                {"action": "ui.rightClick", "target": {"label": "Track * “Audio 1”", "within": "Tracks header"}, "timeoutMs": 1500},
                {"action": "wait.time", "ms": 400},
                {"action": "ui.dump", "window": "@menu", "depth": 4, "limit": 400, "saveAs": "trackHeaderMenu"},
                {"action": "keys.press", "key": "escape"}]}]
            """),
        make("rx-menus", "iZotope RX menu titles", rx, [
            "Every menu path in the RX Audio Editor, including Modules > Open Module Window, Learn and Render, for the RX starter.",
            "The Repair Assistant button's name, and whether the window lists the RX Connect clips."], """
            [{"action": "app.activate"},
             {"action": "menu.list", "saveAs": "menus"},
             {"action": "menu.list", "shortcuts": true, "saveAs": "shortcuts"},
             {"action": "ui.dump", "window": "*", "depth": 5, "limit": 1500, "saveAs": "rxWindow"}]
            """),
        make("live-menus", "Ableton Live menu titles", live, [
            "Every menu path the Ableton Live starter uses.",
            "Options > Computer MIDI Keyboard's title and whether it shows a tick, for the letter-key commands."], """
            [{"action": "app.activate"},
             {"action": "menu.list", "saveAs": "menus"},
             {"action": "menu.list", "shortcuts": true, "saveAs": "shortcuts"}]
            """),
        make("live-track-context", "Ableton Live track header menu", live, [
            "The track header's accessibility role and name, for Link tracks, Unlink tracks and Bounce track in place.",
            "The items on a track header's right-click menu. Open a new Live Set first: its tracks are named 1-Audio to 4-MIDI."], """
            [{"action": "app.activate"},
             {"action": "ui.dump", "window": "*", "depth": 8, "limit": 3000, "saveAs": "liveWindow"},
             {"action": "flow.try", "steps": [
                {"action": "ui.rightClick", "target": {"label": "1-Audio"}, "timeoutMs": 1500},
                {"action": "wait.time", "ms": 400},
                {"action": "ui.dump", "window": "@menu", "depth": 4, "limit": 400, "saveAs": "trackContextMenu"},
                {"action": "keys.press", "key": "escape"}]}]
            """),
        make("live-audio-settings", "Ableton Live audio settings", live, [
            "Settings > Audio: the buffer size control's name, for Buffer size in Live."], """
            [{"action": "app.activate"},
             {"action": "keys.press", "key": "cmd+,"},
             {"action": "wait.time", "ms": 1200},
             {"action": "ui.dump", "window": "*", "depth": 9, "saveAs": "settingsWindows"},
             {"action": "keys.press", "key": "escape"}]
            """),
    ]

    public static func named(_ id: String) -> Probe? { all.first { $0.id == id } }
}

/// What a probe found, written as JSON (everything) and Markdown (to read and paste into an issue).
public struct ProbeReport: Sendable {
    public var probe: Probe
    public var date: Date
    public var appVersion: String?
    public var captures: [(name: String, value: JSONValue)]
    /// Steps that stopped, with why: the rest of the probe still ran.
    public var problems: [String]

    public init(probe: Probe, date: Date = Date(), appVersion: String? = nil, variables: [String: JSONValue], problems: [String] = []) {
        self.probe = probe; self.date = date; self.appVersion = appVersion; self.problems = problems
        // Names saved anywhere, nested steps included (a step inside a Try still records what it read).
        func saved(_ v: JSONValue) -> [String] {
            guard let o = v.objectValue else { return [] }
            return (o["saveAs"]?.stringValue.map { [$0] } ?? [])
                + ["steps", "catch", "then", "else"].flatMap { (o[$0]?.arrayValue ?? []).flatMap(saved) }
        }
        let names = probe.steps.flatMap { saved(.object($0.json)) }
        captures = names.compactMap { n in variables[n].map { (n, $0) } }
    }

    public var json: JSONValue {
        var o: [String: JSONValue] = ["probe": .string(probe.id), "title": .string(probe.title), "app": .string(probe.app),
                                      "date": .string(ISO8601DateFormatter().string(from: date)),
                                      "problems": .array(problems.map(JSONValue.string))]
        if let v = appVersion { o["appVersion"] = .string(v) }
        o["captures"] = .object(Dictionary(captures.map { ($0.name, $0.value) }) { a, _ in a })
        return .object(o)
    }

    public func markdown(maxLines: Int = 1500) -> String {
        var out = ["# \(probe.title)", "",
                   "Probe `\(probe.id)` for \(probe.app)\(appVersion.map { " \($0)" } ?? ""), \(ISO8601DateFormatter().string(from: date)).", "",
                   "It answers:"] + probe.answers.map { "- \($0)" }
        if !problems.isEmpty { out += ["", "## Steps that stopped"] + problems.map { "- \($0)" } }
        for (name, value) in captures {
            out += ["", "## \(name)", ""]
            if let keys = MenuShortcut.list(json: value) {
                out += keys.prefix(maxLines).map { "- `\($0.key)` \($0.title)\($0.enabled ? "" : " (disabled)")" }
            } else if let items = MenuListing.list(json: value) {
                out += items.prefix(maxLines).map(\.line)
                if items.count > maxLines { out.append("- … \(items.count - maxLines) more") }
            } else if let node = UIDumpNode(json: value) {
                out += node.outline(maxLines: maxLines)
            } else if case .array(let a) = value, a.allSatisfy({ UIDumpNode(json: $0) != nil }) {
                for (i, w) in a.enumerated() {
                    out += ["### Window \(i + 1)", ""] + (UIDumpNode(json: w)?.outline(maxLines: maxLines) ?? [])
                }
            } else if case .array(let a) = value, a.allSatisfy({ $0.stringValue != nil }) {
                out += a.prefix(maxLines).map { "- " + ($0.stringValue ?? "") }
            } else {
                out.append("```json\n\((try? JSONValue.encodeString(value)) ?? "")\n```")
            }
        }
        if captures.isEmpty { out += ["", "Nothing was recorded."] }
        return out.joined(separator: "\n") + "\n"
    }
}

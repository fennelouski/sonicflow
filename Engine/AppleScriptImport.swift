import Foundation

/// Turns an AppleScript that drives apps through System Events into macro steps.
/// Lines it can't convert are kept as AppleScript steps, inside the same tell blocks, so nothing is lost.
public enum AppleScriptImport {
    public struct Result: Sendable {
        public var command: Command
        /// Lines turned into native steps.
        public var converted: Int
        /// Lines kept as AppleScript.
        public var kept: Int
        public var notes: [String]
    }

    public static func convert(_ source: String, name: String) -> Result {
        var steps: [Step] = []
        var notes: [String] = []
        var converted = 0, kept = 0
        var tells: [String] = []          // the open tell lines, for wrapping kept lines
        var appStack: [String?] = []      // bundle ID per tell level
        var commandApp: String?
        var pendingRaw: [String] = []
        var skipDepth = 0                 // inside a block we keep whole (if/repeat/try)
        var rawBlock: [String] = []

        func currentApp() -> String? { appStack.last(where: { $0 != nil }) ?? nil }

        func flushRaw() {
            guard !pendingRaw.isEmpty else { return }
            var text = pendingRaw.joined(separator: "\n")
            for tell in tells.reversed() { text = "\(tell)\n\(indent(text))\nend tell" }
            steps.append(Step(action: "system.appleScript", ["source": .string(text)]))
            kept += pendingRaw.count
            pendingRaw = []
        }

        func add(_ step: Step) { flushRaw(); steps.append(step); converted += 1 }

        let lines = joinContinuations(source)
        var i = 0
        while i < lines.count {
            let raw = lines[i]; i += 1
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("--") || line.hasPrefix("#") { continue }
            let lower = line.lowercased()

            // Blocks we don't model are kept whole.
            if skipDepth > 0 {
                rawBlock.append(line)
                if lower.hasPrefix("end") { skipDepth -= 1 }
                else if opensBlock(lower) { skipDepth += 1 }
                if skipDepth == 0 { pendingRaw.append(rawBlock.joined(separator: "\n")); rawBlock = [] }
                continue
            }

            // repeat until exists window "X" … end repeat → wait for window
            if let title = match(lower, line, #"^repeat until (?:\(?\s*)?exists (?:window|sheet) "([^"]+)""#) {
                var j = i
                var body: [String] = []
                while j < lines.count, !lines[j].trimmingCharacters(in: .whitespaces).lowercased().hasPrefix("end repeat") { body.append(lines[j]); j += 1 }
                if body.allSatisfy({ $0.trimmingCharacters(in: .whitespaces).lowercased().hasPrefix("delay") || $0.trimmingCharacters(in: .whitespaces).isEmpty }) {
                    var p: [String: JSONValue] = ["title": .string(title[0]), "timeoutMs": 10_000]
                    if let a = currentApp() { p["app"] = .string(a) }
                    add(Step(action: "wait.window", p))
                    i = j + 1
                    continue
                }
            }

            if opensBlock(lower) && !lower.hasPrefix("tell ") {
                skipDepth = 1; rawBlock = [line]
                notes.append("Kept a \(lower.split(separator: " ").first ?? "") block as AppleScript.")
                continue
            }

            // tell application "X" / tell process "X" / tell application "System Events"
            if lower.hasPrefix("tell "), let what = match(lower, line, #"^tell (application|app|process) "([^"]+)"(.*)$"#) {
                let appName = what[1], rest = what[2].trimmingCharacters(in: .whitespaces)
                let bundle: String? = appName.lowercased() == "system events" ? nil : AppNames.bundleID(forName: appName)
                if bundle == nil && appName.lowercased() != "system events" { notes.append("Didn't recognise the app \"\(appName)\". Its lines are kept as AppleScript.") }
                if rest.lowercased().hasPrefix("to ") {
                    // One-line tell.
                    let inner = String(rest.dropFirst(3))
                    if inner.lowercased() == "activate", let b = bundle { add(Step(action: "app.activate", ["app": .string(b)])); commandApp = commandApp ?? b; continue }
                    if inner.lowercased() == "quit", let b = bundle { add(Step(action: "app.quit", ["app": .string(b)])); continue }
                    pendingRaw.append(line)
                    continue
                }
                flushRaw()
                tells.append(line)
                appStack.append(bundle)
                if let b = bundle, commandApp == nil { commandApp = b }
                continue
            }
            if lower.hasPrefix("end tell") {
                flushRaw()
                if !tells.isEmpty { tells.removeLast(); appStack.removeLast() }
                continue
            }

            if lower == "activate", let a = currentApp() { add(Step(action: "app.activate", ["app": .string(a)])); continue }
            if let m = match(lower, line, #"^activate application "([^"]+)"$"#), let b = AppNames.bundleID(forName: m[0]) {
                add(Step(action: "app.activate", ["app": .string(b)])); commandApp = commandApp ?? b; continue
            }

            // delay 0.5
            if let m = match(lower, line, #"^delay ([0-9.]+)$"#), let secs = Double(m[0]) {
                add(Step(action: "wait.time", ["ms": .number((secs * 1000).rounded())])); continue
            }

            // click menu item "New..." of menu "Track" of menu bar item "Track" of menu bar 1
            if lower.hasPrefix("click menu item ") {
                let names = quoted(line)
                // The path reads inside out: item, menu, (menu item, menu)…, menu bar item.
                var path: [String] = []
                var last: String?
                for n in names.reversed() where n != last { path.append(n); last = n }
                if path.count >= 2 {
                    var p: [String: JSONValue] = ["path": .array(path.map(JSONValue.string))]
                    if let a = currentApp() { p["app"] = .string(a) }
                    add(Step(action: "menu.click", p)); continue
                }
            }

            // click button "Create" of window "New Tracks"  (also checkbox, radio button, pop up button)
            if let m = match(lower, line, #"^click (button|checkbox|radio button|pop up button|menu button|text field) "([^"]+)"(?: of (?:window|sheet 1 of window) "([^"]+)")?"#) {
                let roles = ["button": "button", "checkbox": "checkBox", "radio button": "radioButton", "pop up button": "popUpButton",
                             "menu button": "menuButton", "text field": "textField"]
                var t: [String: JSONValue] = ["role": .string(roles[m[0].lowercased()] ?? "button"), "label": .string(m[1])]
                if m.count > 2, !m[2].isEmpty { t["window"] = .string(m[2]) }
                var p: [String: JSONValue] = ["target": .object(t)]
                if let a = currentApp() { p["app"] = .string(a) }
                add(Step(action: "ui.click", p)); continue
            }

            // keystroke "n" using {command down, shift down}
            if let m = match(lower, line, #"^keystroke "([^"]*)"(?: using \{?([a-z ,]+)\}?)?$"#) {
                let mods = m.count > 1 ? modifiers(m[1]) : []
                if !mods.isEmpty || m[0].count == 1 {
                    add(Step(action: "keys.press", ["key": .string((mods + [m[0].lowercased()]).joined(separator: "+"))]))
                } else {
                    add(Step(action: "keys.type", ["text": .string(m[0])]))
                }
                continue
            }
            // keystroke return / tab / space
            if let m = match(lower, line, #"^keystroke (return|tab|space)(?: using \{?([a-z ,]+)\}?)?$"#) {
                add(Step(action: "keys.press", ["key": .string((modifiers(m.count > 1 ? m[1] : "") + [m[0].lowercased()]).joined(separator: "+"))])); continue
            }
            // key code 36 using {command down}
            if let m = match(lower, line, #"^key code ([0-9]+)(?: using \{?([a-z ,]+)\}?)?$"#), let code = Int(m[0]), let key = keyCodeNames[code] {
                add(Step(action: "keys.press", ["key": .string((modifiers(m.count > 1 ? m[1] : "") + [key]).joined(separator: "+"))])); continue
            }

            if let m = match(lower, line, #"^display notification "([^"]*)"(?: with title "([^"]*)")?"#) {
                var p: [String: JSONValue] = ["message": .string(m[0])]
                if m.count > 1, !m[1].isEmpty { p["title"] = .string(m[1]) }
                add(Step(action: "system.notify", p)); continue
            }
            if let m = match(lower, line, #"^do shell script "((?:[^"\\]|\\.)*)"$"#) {
                add(Step(action: "system.shell", ["command": .string(m[0].replacingOccurrences(of: "\\\"", with: "\"").replacingOccurrences(of: "\\\\", with: "\\"))]))
                notes.append("Shell commands from imported scripts ask for review before their first run.")
                continue
            }
            if let m = match(lower, line, #"^set (?:the )?clipboard to "([^"]*)"$"#) {
                add(Step(action: "system.clipboardSet", ["text": .string(m[0])])); continue
            }
            if let m = match(lower, line, #"^open location "([^"]+)"$"#) {
                add(Step(action: "system.openURL", ["url": .string(m[0])])); continue
            }

            pendingRaw.append(line)
        }
        if !rawBlock.isEmpty { pendingRaw.append(rawBlock.joined(separator: "\n")) }
        flushRaw()
        if kept > 0 { notes.append("\(kept) line\(kept == 1 ? "" : "s") kept as AppleScript. Open them in the editor to convert by hand.") }

        let command = Command(name: name, app: commandApp, tags: ["imported"], summary: "Imported from AppleScript.", steps: steps)
        return Result(command: command, converted: converted, kept: kept, notes: notes)
    }

    // MARK: Helpers

    static let keyCodeNames: [Int: String] = [36: "return", 76: "enter", 48: "tab", 49: "space", 51: "delete", 53: "escape",
                                              123: "left", 124: "right", 125: "down", 126: "up", 115: "home", 119: "end",
                                              116: "pageup", 121: "pagedown", 122: "f1", 120: "f2", 99: "f3", 118: "f4",
                                              96: "f5", 97: "f6", 98: "f7", 100: "f8", 101: "f9", 109: "f10", 103: "f11", 111: "f12"]

    static func modifiers(_ text: String) -> [String] {
        var out: [String] = []
        let t = text.lowercased()
        if t.contains("control down") { out.append("ctrl") }
        if t.contains("option down") { out.append("opt") }
        if t.contains("shift down") { out.append("shift") }
        if t.contains("command down") { out.append("cmd") }
        return out
    }

    static func opensBlock(_ lower: String) -> Bool {
        lower.hasPrefix("if ") && lower.hasSuffix(" then") || lower.hasPrefix("repeat") || lower == "try" || lower.hasPrefix("on ") || lower.hasPrefix("tell ") && !lower.contains(" to ")
    }

    /// AppleScript's ¬ continues a line.
    static func joinContinuations(_ s: String) -> [String] {
        var out: [String] = []
        var buf = ""
        for l in s.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n").components(separatedBy: "\n") {
            if l.hasSuffix("¬") { buf += l.dropLast() + " "; continue }
            out.append(buf + l); buf = ""
        }
        if !buf.isEmpty { out.append(buf) }
        return out
    }

    static func quoted(_ s: String) -> [String] {
        guard let re = try? NSRegularExpression(pattern: #""([^"]*)""#) else { return [] }
        return re.matches(in: s, range: NSRange(s.startIndex..., in: s)).compactMap { Range($0.range(at: 1), in: s).map { String(s[$0]) } }
    }

    /// Case-insensitive match on `lower`, captures taken from `original` so names keep their case.
    static func match(_ lower: String, _ original: String, _ pattern: String) -> [String]? {
        guard let re = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
              let m = re.firstMatch(in: original, range: NSRange(original.startIndex..., in: original)) else { return nil }
        return (1..<m.numberOfRanges).map { Range(m.range(at: $0), in: original).map { String(original[$0]) } ?? "" }
    }

    static func indent(_ s: String) -> String { s.split(separator: "\n", omittingEmptySubsequences: false).map { "    " + $0 }.joined(separator: "\n") }
}

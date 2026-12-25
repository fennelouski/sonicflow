import Foundation

/// Every failure names the step, the control it wanted and a suggested fix (PRD: plain error messages).
public enum AutomationError: Error, LocalizedError, Equatable, Sendable {
    case elementNotFound(Target, window: String?, timeoutMs: Int)
    case elementStillPresent(Target, timeoutMs: Int)
    case windowNotFound(String, timeoutMs: Int)
    case dialogStillOpen(String, timeoutMs: Int)
    case menuItemNotFound([String])
    case menuItemDisabled([String])
    case appNotRunning(String)
    case appNotInstalled(String)
    case requirementNotMet(app: String, required: String, found: String?)
    case unknownAction(String)
    case invalidStep(String)
    case timedOut(ms: Int)
    case conditionNotMet(timeoutMs: Int)
    case shellFailed(code: Int32, output: String)
    case appleScriptFailed(String)
    case commandNotFound(String)
    case presetNotFound(command: String, preset: String)
    case cancelledByUser
    case stoppedByPanic
    case permissionMissing(String)
    case fileNotFound(String)
    case actionFailed(String)
    case unsupportedOnThisPlatform(String)
    case needsReview(String)
    /// Run from here named a step past the end.
    case noSuchStep(start: Int, count: Int)

    public var errorDescription: String? { userMessage }

    public var userMessage: String {
        switch self {
        case .elementNotFound(let t, let w, let ms):
            let where_ = (t.window ?? w).map { $0 == Target.openDialog ? " in an open dialog" : " in the \($0) window" } ?? ""
            return "It was looking for \(t.plainDescription)\(where_) and didn't find it after \(Self.seconds(ms))."
        case .elementStillPresent(let t, let ms):
            return "It waited for \(t.plainDescription) to go away, and it was still there after \(Self.seconds(ms))."
        case .windowNotFound(let title, let ms):
            return "It waited for the \(title) window and it didn't appear after \(Self.seconds(ms))."
        case .dialogStillOpen(let title, let ms):
            return "It waited for dialogs to close, and \(title.isEmpty ? "one" : "the \(title) dialog") was still open after \(Self.seconds(ms))."
        case .menuItemNotFound(let path):
            return "It couldn't find the menu item \(path.joined(separator: " > "))."
        case .menuItemDisabled(let path):
            return "The menu item \(path.joined(separator: " > ")) is greyed out right now."
        case .appNotRunning(let app):
            return "\(AppNames.display(app)) isn't running."
        case .appNotInstalled(let app):
            return "\(AppNames.display(app)) isn't installed on this Mac."
        case .requirementNotMet(let app, let required, let found):
            return "This command needs \(AppNames.display(app)) \(required), and this Mac has \(found ?? "an unknown version")."
        case .unknownAction(let a):
            return "This step uses an action called \(a) that this version doesn't know."
        case .invalidStep(let why):
            return "This step is set up wrong: \(why)"
        case .timedOut(let ms):
            return "The step didn't finish within \(Self.seconds(ms))."
        case .conditionNotMet(let ms):
            return "The condition wasn't met after \(Self.seconds(ms))."
        case .shellFailed(let code, let out):
            let tail = out.split(separator: "\n").suffix(3).joined(separator: " ")
            return "The shell command exited with code \(code)." + (tail.isEmpty ? "" : " It said: \(tail)")
        case .appleScriptFailed(let msg):
            return "The AppleScript stopped with an error: \(msg)"
        case .commandNotFound(let id):
            return "It tried to run a command (\(id)) that isn't in your library."
        case .presetNotFound(let c, let p):
            return "\(c) has no preset called \"\(p)\". It may have been renamed or deleted."
        case .cancelledByUser:
            return "You cancelled the prompt."
        case .stoppedByPanic:
            return "Stopped by the panic key."
        case .permissionMissing(let p):
            return "macOS hasn't given this app \(p) permission yet."
        case .fileNotFound(let p):
            return "There's no file at \(p)."
        case .actionFailed(let m):
            return m
        case .unsupportedOnThisPlatform(let a):
            return "\(a) only works in the Mac app."
        case .noSuchStep(let start, let count):
            return "This command has \(count) step\(count == 1 ? "" : "s"), so it can't start at step \(start)."
        case .needsReview(let name):
            return "\(name) came from an imported pack and uses shell or AppleScript. Review it once before it runs."
        }
    }

    public var suggestion: String {
        switch self {
        case .elementNotFound:
            return "Another window may be covering the dialog, or the control has a new name after an app update. Open the step in the inspector to pick the control again."
        case .elementStillPresent:
            return "Raise the timeout if the app is busy, or check that the step before it really closes the control."
        case .windowNotFound:
            return "Check the window title in the inspector. Some apps rename dialogs between versions."
        case .dialogStillOpen:
            return "Close the dialog, or add a step that presses its button before this one."
        case .menuItemNotFound:
            return "Menu names change between versions. Open the menu once and copy the exact path from the inspector."
        case .menuItemDisabled:
            return "The app may need a selection first. Add a step that selects a track or clip before this one."
        case .appNotRunning:
            return "Add an App > Launch step at the start, or open the app first."
        case .appNotInstalled:
            return "Install the app, or edit the command to target the app you use."
        case .requirementNotMet:
            return "Run the update check from Troubleshooting to see which steps need changes for this version."
        case .unknownAction:
            return "Update the app, or replace the step with one from the action picker."
        case .invalidStep:
            return "Open the step in the macro editor and fill in the missing setting."
        case .timedOut, .conditionNotMet:
            return "Raise the step's timeout or add a wait before it."
        case .shellFailed:
            return "Run the command in Terminal to see the full output."
        case .appleScriptFailed:
            return "Open the script in Script Editor to see where it stops."
        case .commandNotFound:
            return "Install the pack that holds it, or point the step at another command."
        case .presetNotFound:
            return "Open the command's presets and pick one that exists, or point this at the command itself."
        case .cancelledByUser, .stoppedByPanic:
            return "Run it again when you're ready."
        case .permissionMissing:
            return "Open Settings > Permissions and turn it on."
        case .fileNotFound:
            return "Check the path. Paths that differ per Mac can use a variable that resolves on each Mac."
        case .actionFailed:
            return "Step through the command to see what the app looked like at this point."
        case .unsupportedOnThisPlatform:
            return "Run it from the Mac app."
        case .noSuchStep:
            return "Pick a step from the list, or run the whole command."
        case .needsReview:
            return "Open the command, check what it does, and choose Allow."
        }
    }

    static func seconds(_ ms: Int) -> String {
        if ms % 1000 == 0 { let s = ms / 1000; return s == 1 ? "1 second" : "\(s) seconds" }
        return String(format: "%.1f seconds", Double(ms) / 1000)
    }
}

/// Friendly names for common bundle identifiers.
public enum AppNames {
    public static let known: [String: String] = [
        "com.avid.ProTools": "Pro Tools",
        "com.apple.logic10": "Logic Pro",
        "com.ableton.live": "Ableton Live",
        "com.izotope.RX": "iZotope RX",
        "com.steinberg.cubase": "Cubase",
        "com.steinberg.nuendo": "Nuendo",
        "com.apple.finder": "Finder",
        "com.apple.Safari": "Safari",
    ]
    public static func display(_ bundleID: String) -> String {
        if let k = known[bundleID] { return k }
        // A versioned member, such as com.steinberg.cubase14: Cubase 14.
        let family = AppFamily.canonical(bundleID)
        if family != bundleID, let name = known[family] { return AppFamily.versionNumber(bundleID).map { "\(name) \($0)" } ?? name }
        return bundleID.split(separator: ".").last.map(String.init) ?? bundleID
    }

    /// "Pro Tools" → "com.avid.ProTools". Also knows process names that differ from app names.
    public static func bundleID(forName name: String) -> String? {
        let aliases: [String: String] = ["logic pro x": "com.apple.logic10", "live": "com.ableton.live", "izotope rx": "com.izotope.RX", "rx": "com.izotope.RX"]
        let n = name.lowercased()
        if let a = aliases[n] { return a }
        // RX by any version: "RX 8", "iZotope RX 11", "iZotope RX 12 Audio Editor".
        let rx = n.hasPrefix("izotope ") ? String(n.dropFirst(8)) : n
        if rx.hasPrefix("rx ") {
            let words = rx.dropFirst(3).split(separator: " ")
            if let v = words.first, v.allSatisfy(\.isNumber), words.dropFirst().joined(separator: " ").isEmpty || words.dropFirst().joined(separator: " ") == "audio editor" {
                return "com.izotope.RX"
            }
        }
        // Steinberg's apps by any version or edition: "Cubase", "Cubase 14", "Cubase Pro 14", "Nuendo 15".
        for (word, id) in [("cubase", "com.steinberg.cubase"), ("nuendo", "com.steinberg.nuendo")] where n == word || n.hasPrefix(word + " ") {
            let rest = n.dropFirst(word.count).split(separator: " ")
            if rest.allSatisfy({ $0.allSatisfy(\.isNumber) || ["pro", "artist", "elements"].contains(String($0)) }) { return id }
        }
        if name.contains(".") && !name.contains(" ") { return name }
        return known.first { $0.value.lowercased() == n }?.key
    }
}

/// Short human summaries of steps, used in the run log and the macro editor.
public enum StepDescriber {
    public static func describe(_ step: Step) -> String {
        let text = describeAction(step)
        guard let range = step.appVersions else { return text }
        return text + " (only for version \(range))"
    }

    static func describeAction(_ step: Step) -> String {
        let a = step.action
        func s(_ k: String) -> String { step[k]?.stringValue ?? "" }
        let t = step.target
        let within = t?.within.map { " in \($0)" } ?? ""
        let title = t?.label ?? t?.identifier ?? ""
        // What the step acts on: "button OK", or for a control with no title, "text field 2 in New Tracks".
        let kind = Target.friendlyRole(t?.role)
        let untitled = kind + ((t?.index).map { $0 > 0 ? " \($0 + 1)" : "" } ?? "") + (within.isEmpty ? t?.window.map { " in \($0)" } ?? "" : within)
        let what = title.isEmpty ? untitled : "\(kind) \(title)\(within)"
        let tl = title.isEmpty ? untitled : title + within
        switch a {
        case "menu.click": return "Menu. " + (step["path"]?.arrayValue?.compactMap(\.stringValue).joined(separator: ", ") ?? "")
        case "menu.isEnabled": return "Check menu " + (step["path"]?.arrayValue?.compactMap(\.stringValue).joined(separator: ", ") ?? "")
        case "wait.window": return "Wait for window \(s("title"))"
        case "wait.noDialog": return "Wait until no dialogs are open"
        case "wait.element": return "Wait for \(what)"
        case "wait.elementGone": return "Wait for \(what) to close"
        case "wait.time": return "Wait \(step["ms"]?.intValue ?? 0) ms"
        case "wait.condition": return "Wait until condition"
        case "ui.click":
            let held = step["modifiers"]?.stringValue.map { KeyChord.modifiers(parsing: $0) } ?? []
            let mods = held.sorted().map(\.symbol).joined(separator: "-")
            return (mods.isEmpty ? "Click" : "\(mods)-click") + " \(what)"
        case "ui.doubleClick": return "Double-click \(what)"
        case "ui.rightClick":
            let item = step["item"]?.arrayValue?.compactMap(\.stringValue) ?? step["item"]?.stringValue.map { [$0] } ?? []
            return "Right-click \(what)" + (item.isEmpty ? "" : ", then choose \(item.joined(separator: " > "))")
        case "ui.setValue":
            let v = step["value"]?.arrayValue?.compactMap(\.stringValue).joined(separator: " > ") ?? s("value")
            return "Set \(tl) to \(v)"
        case "ui.getValue": return "Read \(tl)"
        case "ui.select": return "Select \(s("value")) in \(tl)"
        case "ui.exists": return "Check \(tl) exists"
        case "ui.dump": return s("window") == "*" ? "Record every window's controls" : s("window").isEmpty ? "Record the front window's controls" : "Record the controls in \(s("window"))"
        case "menu.list":
            let path = step["path"]?.arrayValue?.compactMap(\.stringValue) ?? []
            return path.isEmpty ? "List every menu item" : "List the items in " + path.joined(separator: " > ")
        case "keys.press":
            let menu = MenuShortcuts.menu(of: step)
            let press = "ress \(s("key"))" + (s("logicKey").isEmpty ? "" : ", or your own key for it in Logic")
            return menu.isEmpty ? "P" + press : "Choose \(menu.joined(separator: " > ")), or p" + press
        case "keys.type": return s("text").contains("{{") ? "Type \(s("text").replacingOccurrences(of: "{{", with: "").replacingOccurrences(of: "}}", with: ""))" : "Type \"\(s("text"))\""
        case "keys.hold": return "Hold \(s("key"))"
        case "keys.release": return "Release \(s("key"))"
        case "app.launch": return "Launch \(AppNames.display(s("app")))"
        case "app.activate": return "Switch to \(AppNames.display(s("app")))"
        case "app.quit": return "Quit \(AppNames.display(s("app")))"
        case "flow.if": return "If condition"
        case "flow.repeat": return "Repeat \(step["times"]?.intValue ?? 0) times"
        case "flow.forEach": return "For each item"
        case "flow.runCommand": return "Run command \(s("command"))"
        case "flow.stop": return "Stop"
        case "flow.try": return "Try"
        case "system.log": return "Log \"\(s("message"))\""
        case "system.shell": return "Run shell command"
        case "system.setVariable": return "Set \(s("name"))"
        case "text.nextNumber": return "Next number after \(s("text"))" + (step.saveAs.map { " as \($0)" } ?? "")
        case "system.calculate": return "Calculate \(s("expression"))" + (step.saveAs.map { " as \($0)" } ?? "")
        case "state.set": return "Set state \(s("key"))"
        case "state.get": return "Read state \(s("key"))"
        case "deck.show": return s("device").isEmpty ? "Show deck \(s("deck"))" : "Show deck \(s("deck")) on \(s("device"))"
        case "files.zip": return "Zip \((s("path") as NSString).lastPathComponent)"
        case "files.createFolder": return "Create folder \((s("path") as NSString).lastPathComponent)"
        case "files.readText": return "Read \((s("path") as NSString).lastPathComponent)"
        case "files.writeText": return "Write \((s("path") as NSString).lastPathComponent)"
        case "files.list": return "List files in \((s("path") as NSString).lastPathComponent)"
        case "input.prompt": return "Ask \"\(s("prompt"))\""
        case "input.choose": return "Ask to choose \"\(s("prompt"))\""
        case "input.confirm": return "Confirm \"\(s("prompt"))\""
        case "system.appleScript": return step["file"] != nil ? "Run AppleScript \(URL(fileURLWithPath: s("file")).lastPathComponent)" : "Run AppleScript"
        case "system.notify": return "Notify \"\(s("message"))\""
        case "files.rename": return "Rename to \(s("to"))"
        case "files.trash": return "Move \((s("path") as NSString).lastPathComponent) to the Trash"
        case "files.move": return "Move to \(s("to"))"
        case "files.copy": return "Copy to \(s("to"))"
        case "midi.sendNote": return "Send MIDI note \(s("note"))"
        case "midi.sendCC": return "Send MIDI CC \(s("cc"))"
        case "osc.send": return "Send OSC \(s("address"))"
        case "ptsl.selectTracks": return "Select \(s("tracks")) in Pro Tools"
        case "ptsl.trackState": return "\(s("state")) \(s("value").isEmpty ? "on" : s("value").lowercased()): \(s("tracks"))"
        case "ptsl.tracks": return "Get Pro Tools tracks"
        case "ptsl.bouncePlan": return "Plan bounces for \(s("sessions"))"
        case "ptsl.bounceQueue": return "Run the bounce queue"
        case "logic.bouncePlan": return "Plan Logic bounces for \(s("projects"))"
        case "logic.bounceQueue": return "Run the Logic bounce queue"
        case "ptsl.nextSession": return "Find the next Pro Tools session"
        case "app.frontmost": return "Read which app is in front"
        case "ui.contextMenuSet": return "\(s("wanted")) on " + (step.target?.plainDescription ?? "a control") + ", unless it already is"
        case "ui.describe": return "Read " + (step.target?.plainDescription ?? "a control")
        case "window.describe": return s("title").isEmpty ? "Read the main window" : "Read the \(s("title")) window"
        case "ptsl.session": return "Get Pro Tools session info"
        case "ptsl.send": return "Pro Tools SDK \(s("command"))"
        default:
            return a.split(separator: ".").map { $0.prefix(1).uppercased() + $0.dropFirst() }.joined(separator: " ")
        }
    }
}

extension AutomationError {
    /// True when the error means something wasn't on screen, as opposed to the step itself being wrong.
    public var isMissingOnScreen: Bool {
        switch self {
        case .elementNotFound, .windowNotFound, .menuItemNotFound, .menuItemDisabled, .conditionNotMet, .elementStillPresent, .dialogStillOpen: return true
        default: return false
        }
    }
}

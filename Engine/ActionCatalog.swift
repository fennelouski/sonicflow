import Foundation

/// Describes an action for the action picker, per-step settings and dry runs.
public struct ActionSpec: Sendable, Identifiable, Hashable {
    public enum ParamKind: Hashable, Sendable {
        case text, multiline, number, bool, target, menuPath, keys, app, file, steps, condition, json, command, deck, streamDeck
        case choice([String])
    }
    public struct Param: Sendable, Hashable {
        public var key: String
        public var label: String
        public var kind: ParamKind
        public var required: Bool
        public var placeholder: String?
        public init(_ key: String, _ label: String, _ kind: ParamKind, required: Bool = false, placeholder: String? = nil) {
            self.key = key; self.label = label; self.kind = kind; self.required = required; self.placeholder = placeholder
        }
    }

    public var id: String { name }
    public var name: String
    public var group: String
    public var title: String
    public var summary: String
    public var params: [Param]
    public var defaultTimeoutMs: Int
    /// True when the action changes something. In a dry run these are skipped unless `dryRunAware`.
    public var sideEffect: Bool
    /// True when the handler checks `ctx.dryRun` itself, such as UI actions that resolve their target without clicking.
    public var dryRunAware: Bool
    /// Only available in the Mac app.
    public var macOnly: Bool
    /// Ships in a later release. Shown greyed out in the picker.
    public var release: String

    public init(_ name: String, group: String, title: String, summary: String, params: [Param] = [], defaultTimeoutMs: Int = 5000,
                sideEffect: Bool = true, dryRunAware: Bool = false, macOnly: Bool = false, release: String = "V1") {
        self.name = name; self.group = group; self.title = title; self.summary = summary; self.params = params
        self.defaultTimeoutMs = defaultTimeoutMs; self.sideEffect = sideEffect; self.dryRunAware = dryRunAware
        self.macOnly = macOnly; self.release = release
    }
}

/// The built-in actions for V1, grouped as in the PRD.
public enum ActionCatalog {
    typealias P = ActionSpec.Param
    static let target = P("target", "Control", .target, required: true)
    static let timeout = P("timeoutMs", "Timeout (ms)", .number, placeholder: "5000")

    public static let all: [ActionSpec] = [
        // App
        .init("app.launch", group: "App", title: "Launch", summary: "Open an app and wait until it's ready", params: [P("app", "App", .app, required: true)], defaultTimeoutMs: 30000, macOnly: true),
        .init("app.activate", group: "App", title: "Activate", summary: "Bring an app to the front", params: [P("app", "App", .app, required: true)], macOnly: true),
        .init("app.quit", group: "App", title: "Quit", summary: "Quit an app", params: [P("app", "App", .app, required: true)], macOnly: true),
        .init("app.isRunning", group: "App", title: "Is running", summary: "True if the app is open", params: [P("app", "App", .app, required: true)], sideEffect: false, macOnly: true),
        .init("app.frontmost", group: "App", title: "App in front", summary: "The bundle ID of the app in front, such as com.avid.ProTools", params: [P("saveAs", "Save as", .text)], sideEffect: false, macOnly: true),
        // Menu
        .init("menu.click", group: "Menu", title: "Click menu item", summary: "Choose a menu item by its path", params: [P("path", "Menu path", .menuPath, required: true), P("app", "App", .app)], dryRunAware: true, macOnly: true),
        .init("menu.isEnabled", group: "Menu", title: "Is enabled", summary: "True if the menu item can be chosen", params: [P("path", "Menu path", .menuPath, required: true), P("app", "App", .app)], sideEffect: false, macOnly: true),
        .init("menu.list", group: "Menu", title: "List menu items", summary: "The items in a menu or submenu, with whether each can be chosen, is ticked or opens a submenu; with no path, every item in the app's menus. Can list the items that have a keyboard shortcut instead, with their keys", params: [P("path", "Menu path", .menuPath), P("app", "App", .app), P("shortcuts", "Only items with a shortcut", .bool), P("saveAs", "Save as", .text)], sideEffect: false, macOnly: true),
        .init("menu.isChecked", group: "Menu", title: "Is checked", summary: "True if the menu item has a checkmark", params: [P("path", "Menu path", .menuPath, required: true), P("app", "App", .app)], sideEffect: false, macOnly: true),
        // UI
        .init("ui.click", group: "UI", title: "Click", summary: "Press a button or control. Hold keys or Mouse clicks it with the pointer, for apps that ignore a plain press", params: [target, P("modifiers", "Hold keys", .text, placeholder: "shift+cmd"), P("mouse", "Click with the mouse", .bool), P("offsetX", "From the left edge", .number), P("offsetY", "From the top edge", .number)], dryRunAware: true, macOnly: true),
        .init("ui.doubleClick", group: "UI", title: "Double-click", summary: "Double-click a control", params: [target], dryRunAware: true, macOnly: true),
        .init("ui.rightClick", group: "UI", title: "Right-click", summary: "Open a control's context menu, and choose an item in it if you name one", params: [target, P("item", "Menu item", .menuPath), P("modifiers", "Hold keys", .text, placeholder: "opt+shift")], dryRunAware: true, macOnly: true),
        .init("ui.contextMenuSet", group: "UI", title: "Set from right-click menu", summary: "For a control whose right-click menu offers one of two opposite items: choose the one you want, or leave it alone if only the opposite is there. Stops if the menu has both or neither. Gives true if it changed", params: [target, P("wanted", "Item to choose", .text, required: true, placeholder: "Make Active"), P("opposite", "Its opposite", .text, required: true, placeholder: "Make Inactive"), P("saveAs", "Save as", .text)], dryRunAware: true, macOnly: true),
        .init("ui.describe", group: "UI", title: "Describe control", summary: "One control's role, title, description, value, whether it's enabled, and its frame on screen as x, y, w and h", params: [target, P("saveAs", "Save as", .text)], sideEffect: false, macOnly: true),
        .init("ui.setValue", group: "UI", title: "Set value", summary: "Fill a field or choose from a pop-up menu. A list of names opens submenus", params: [target, P("value", "Value", .text, required: true), P("modifiers", "Hold keys", .text, placeholder: "opt+shift")], dryRunAware: true, macOnly: true),
        .init("ui.getValue", group: "UI", title: "Get value", summary: "Read a control's value into a variable", params: [target, P("saveAs", "Save as", .text)], sideEffect: false, macOnly: true),
        .init("ui.select", group: "UI", title: "Select", summary: "Select a row, tab or item", params: [target, P("value", "Item", .text)], dryRunAware: true, macOnly: true),
        .init("ui.popUpFind", group: "UI", title: "Find in pop-up menu", summary: "Open a pop-up menu and choose an item by name, however its submenus are arranged, such as a plug-in by category, by maker or in a flat list", params: [target, P("name", "Item name", .text, required: true, placeholder: "EQ3 7-Band"), P("path", "Exact path, tried first", .menuPath), P("width", "Width", .choice(["mono", "stereo"])), P("replace", "Replace a plug-in already there", .bool), P("saveAs", "Save path as", .text)], dryRunAware: true, macOnly: true),
        .init("ui.popUpItems", group: "UI", title: "List pop-up menu", summary: "Open a pop-up menu, read every item in it and its submenus, and close it again: each item's path, and whether it's checked or greyed out", params: [target, P("rightClick", "Its right-click menu", .bool), P("depth", "Levels", .number), P("limit", "Most items", .number), P("saveAs", "Save as", .text)], sideEffect: false, macOnly: true),
        .init("ui.scrollTo", group: "UI", title: "Scroll to", summary: "Scroll a control into view", params: [target], dryRunAware: true, macOnly: true),
        .init("ui.dump", group: "UI", title: "Dump controls", summary: "A window's controls as a tree, with roles, titles, descriptions and values, for working out a target or reporting what an app shows", params: [P("window", "Window title", .text, placeholder: "Playback Engine, * for every window, or @menu for an open context menu"), P("depth", "Levels", .number), P("limit", "Most controls", .number), P("app", "App", .app), P("saveAs", "Save as", .text)], sideEffect: false, macOnly: true),
        .init("ui.list", group: "UI", title: "List", summary: "Every control that matches, with its role, title, description and value", params: [target, P("details", "Position and greyed-out state", .bool), P("saveAs", "Save as", .text)], sideEffect: false, macOnly: true),
        .init("ui.table", group: "UI", title: "Read table", summary: "A table's columns and rows of cell text, with which rows are selected, such as Pro Tools' Memory Locations", params: [target, P("saveAs", "Save as", .text)], sideEffect: false, macOnly: true),
        .init("ui.exists", group: "UI", title: "Exists", summary: "True if the control is on screen", params: [target], sideEffect: false, macOnly: true),
        // Window
        .init("window.focus", group: "Window", title: "Focus", summary: "Bring a window to the front", params: [P("title", "Window title", .text, required: true), P("app", "App", .app)], dryRunAware: true, macOnly: true),
        .init("window.move", group: "Window", title: "Move", summary: "Move a window", params: [P("title", "Window title", .text, required: true), P("x", "X", .number), P("y", "Y", .number)], dryRunAware: true, macOnly: true),
        .init("window.resize", group: "Window", title: "Resize", summary: "Resize a window", params: [P("title", "Window title", .text, required: true), P("width", "Width", .number), P("height", "Height", .number)], dryRunAware: true, macOnly: true),
        .init("window.close", group: "Window", title: "Close", summary: "Close a window", params: [P("title", "Window title", .text, required: true)], dryRunAware: true, macOnly: true),
        .init("window.describe", group: "Window", title: "Describe window", summary: "A window's title and its frame on screen as x, y, w and h. The app's main window if you name none", params: [P("title", "Window title", .text), P("app", "App", .app), P("saveAs", "Save as", .text)], sideEffect: false, macOnly: true),
        .init("window.list", group: "Window", title: "List", summary: "Titles of an app's open windows", params: [P("app", "App", .app)], sideEffect: false, macOnly: true),
        // Keys
        .init("keys.press", group: "Keys", title: "Press", summary: "Press a key or shortcut, such as cmd+s. With a menu item, choose that instead when the app has it, so a changed key command can't do something else", params: [P("key", "Shortcut", .keys, required: true), P("menu", "Menu item to use first", .menuPath), P("logicKey", "Logic command number", .text), P("app", "Send to app", .app)], macOnly: true),
        .init("keys.type", group: "Keys", title: "Type", summary: "Type text", params: [P("text", "Text", .text, required: true)], macOnly: true),
        .init("keys.hold", group: "Keys", title: "Hold", summary: "Hold a key down until released", params: [P("key", "Key", .keys, required: true)], macOnly: true),
        .init("keys.release", group: "Keys", title: "Release", summary: "Release a held key", params: [P("key", "Key", .keys, required: true)], macOnly: true),
        // Mouse
        .init("mouse.click", group: "Mouse", title: "Click", summary: "Click at a point, relative to the screen or a window", params: [P("x", "X", .number, required: true), P("y", "Y", .number, required: true), P("relativeTo", "Relative to", .choice(["screen", "window"])), P("window", "Window title", .text), P("button", "Button", .choice(["left", "right"])), P("count", "Clicks", .number)], macOnly: true),
        .init("mouse.drag", group: "Mouse", title: "Drag", summary: "Drag from one point to another", params: [P("fromX", "From X", .number), P("fromY", "From Y", .number), P("toX", "To X", .number), P("toY", "To Y", .number), P("relativeTo", "Relative to", .choice(["screen", "window"])), P("window", "Window title", .text), P("modifiers", "Hold keys", .text, placeholder: "opt")], macOnly: true),
        .init("mouse.position", group: "Mouse", title: "Position", summary: "Where the pointer is, as x and y from the top-left corner of the main display", params: [P("saveAs", "Save as", .text)], sideEffect: false, macOnly: true),
        .init("mouse.move", group: "Mouse", title: "Move", summary: "Move the pointer", params: [P("x", "X", .number), P("y", "Y", .number), P("relativeTo", "Relative to", .choice(["screen", "window"])), P("window", "Window title", .text)], macOnly: true),
        .init("mouse.scroll", group: "Mouse", title: "Scroll", summary: "Scroll the wheel", params: [P("dx", "Horizontal", .number), P("dy", "Vertical", .number)], macOnly: true),
        // Wait
        .init("wait.window", group: "Wait", title: "Window", summary: "Wait for a window or dialog to appear", params: [P("title", "Window title", .text, required: true), P("app", "App", .app), timeout], sideEffect: false, macOnly: true),
        .init("wait.noDialog", group: "Wait", title: "No dialogs", summary: "Wait until the app has no dialog or sheet open", params: [P("app", "App", .app), timeout], defaultTimeoutMs: 10000, sideEffect: false, macOnly: true),
        .init("wait.element", group: "Wait", title: "Control", summary: "Wait for a control to appear", params: [target, timeout], sideEffect: false, macOnly: true),
        .init("wait.elementGone", group: "Wait", title: "Control gone", summary: "Wait for a control or progress bar to go away", params: [target, timeout], defaultTimeoutMs: 60000, sideEffect: false, macOnly: true),
        .init("wait.time", group: "Wait", title: "Time", summary: "Pause for a fixed time. Prefer the other waits.", params: [P("ms", "Milliseconds", .number, required: true)], sideEffect: false),
        .init("wait.condition", group: "Wait", title: "Condition", summary: "Wait until a condition is true", params: [P("condition", "Condition", .condition, required: true), timeout], sideEffect: false),
        // Flow
        .init("flow.if", group: "Flow", title: "If", summary: "Run steps only when a condition is true", params: [P("condition", "Condition", .condition, required: true), P("then", "Then", .steps), P("else", "Else", .steps)], sideEffect: false),
        .init("flow.repeat", group: "Flow", title: "Repeat", summary: "Run steps a number of times", params: [P("times", "Times", .number, required: true), P("steps", "Steps", .steps)], sideEffect: false),
        .init("flow.forEach", group: "Flow", title: "For each", summary: "Run steps for each item in a list", params: [P("items", "Items", .json, required: true), P("as", "Item name", .text, placeholder: "item"), P("steps", "Steps", .steps)], sideEffect: false),
        .init("flow.runCommand", group: "Flow", title: "Run command", summary: "Run another command from the library", params: [P("command", "Command", .command, required: true), P("inputs", "Inputs", .json)], sideEffect: false),
        .init("flow.stop", group: "Flow", title: "Stop", summary: "End the command here", params: [P("message", "Message", .text)], sideEffect: false),
        .init("flow.try", group: "Flow", title: "Try", summary: "Run steps, and run other steps if they fail", params: [P("steps", "Try", .steps), P("catch", "If it fails", .steps)], sideEffect: false),
        // Input
        .init("input.prompt", group: "Input", title: "Ask for text", summary: "Ask for a value mid-run, such as a mix name", params: [P("prompt", "Question", .text, required: true), P("default", "Default", .text), P("saveAs", "Save as", .text, required: true)], defaultTimeoutMs: 600000, sideEffect: false),
        .init("input.choose", group: "Input", title: "Choose", summary: "Ask to pick from a list, or from a list in state", params: [P("prompt", "Question", .text, required: true), P("options", "Options", .json), P("fromState", "Choose from state", .text, placeholder: "protools.markers"), P("saveAs", "Save as", .text, required: true), P("onStreamDeck", "Ask on the Stream Deck", .bool), P("device", "Stream Deck", .streamDeck, placeholder: "The first one")], defaultTimeoutMs: 600000, sideEffect: false),
        .init("input.confirm", group: "Input", title: "Confirm", summary: "Ask yes or no. Stops on no.", params: [P("prompt", "Question", .text, required: true)], defaultTimeoutMs: 600000, sideEffect: false),
        // Files
        .init("files.move", group: "Files", title: "Move", summary: "Move a file or folder", params: [P("path", "File", .file, required: true), P("to", "To", .file, required: true)]),
        .init("files.copy", group: "Files", title: "Copy", summary: "Copy a file or folder", params: [P("path", "File", .file, required: true), P("to", "To", .file, required: true)]),
        .init("files.rename", group: "Files", title: "Rename", summary: "Rename a file in place", params: [P("path", "File", .file, required: true), P("to", "New name", .text, required: true)]),
        .init("files.trash", group: "Files", title: "Move to Trash", summary: "Move a file or folder to the Trash, where it can be put back", params: [P("path", "File or folder", .file, required: true)], macOnly: true),
        .init("files.zip", group: "Files", title: "Zip", summary: "Make a zip archive", params: [P("path", "File or folder", .file, required: true), P("to", "Zip file", .file)], defaultTimeoutMs: 300000),
        .init("files.reveal", group: "Files", title: "Reveal", summary: "Show a file in Finder", params: [P("path", "File", .file, required: true)], macOnly: true),
        .init("files.exists", group: "Files", title: "Exists", summary: "True if the file is there", params: [P("path", "File", .file, required: true)], sideEffect: false),
        .init("files.list", group: "Files", title: "List", summary: "Files in a folder, optionally matching a pattern", params: [P("path", "Folder", .file, required: true), P("pattern", "Pattern", .text, placeholder: "*.wav"), P("recursive", "Look in subfolders too", .bool)], sideEffect: false),
        .init("files.createFolder", group: "Files", title: "Create folder", summary: "Make a folder, and any folders above it that are missing", params: [P("path", "Folder", .file, required: true)]),
        .init("files.readText", group: "Files", title: "Read text", summary: "Read a text file into a variable", params: [P("path", "File", .file, required: true), P("saveAs", "Save as", .text)], sideEffect: false),
        .init("files.writeText", group: "Files", title: "Write text", summary: "Write a text file, replacing what's there or adding to the end", params: [P("path", "File", .file, required: true), P("text", "Text", .multiline, required: true), P("append", "Add to the end", .bool)]),
        // System
        .init("system.shell", group: "System", title: "Shell", summary: "Run a shell command", params: [P("command", "Command", .multiline, required: true), P("cwd", "Folder", .file)], defaultTimeoutMs: 300000),
        .init("system.appleScript", group: "System", title: "AppleScript", summary: "Run an AppleScript, from text or a file", params: [P("source", "Script", .multiline), P("file", "Script file", .file)], defaultTimeoutMs: 120000),
        .init("system.notify", group: "System", title: "Notify", summary: "Show a notification", params: [P("message", "Message", .text, required: true), P("title", "Title", .text)]),
        .init("system.clipboardGet", group: "System", title: "Read clipboard", summary: "Read text from the clipboard", params: [P("saveAs", "Save as", .text)], sideEffect: false),
        .init("system.clipboardSet", group: "System", title: "Set clipboard", summary: "Put text on the clipboard", params: [P("text", "Text", .text, required: true)]),
        .init("system.openURL", group: "System", title: "Open URL", summary: "Open a link or file in its default app", params: [P("url", "URL", .text, required: true)]),
        .init("system.log", group: "System", title: "Log", summary: "Write a line to the run log", params: [P("message", "Message", .text, required: true)], sideEffect: false),
        .init("system.calculate", group: "System", title: "Calculate", summary: "Work out a number, such as tempo + 1, and keep it in a variable. + - * / %, brackets, min, max, round, floor, ceil, abs and clamp", params: [P("expression", "Calculation", .text, required: true), P("digits", "Pad to digits", .number, placeholder: "No padding")], sideEffect: false),
        .init("text.nextNumber", group: "System", title: "Next number", summary: "Add one to the last number in a name, keeping its zeros: Mix v12 becomes Mix v13, Take 07 becomes Take 08", params: [P("text", "Name", .text, required: true), P("start", "If it has no number, add", .number, placeholder: "2")], sideEffect: false),
        .init("system.setVariable", group: "System", title: "Set variable", summary: "Store a value for later steps", params: [P("name", "Name", .text, required: true), P("value", "Value", .text)], sideEffect: false),
        .init("deck.show", group: "System", title: "Show deck", summary: "Show a deck on your Stream Decks and phones, or a surface on phones", params: [P("deck", "Deck or surface", .deck, required: true), P("device", "Stream Deck or phone", .streamDeck, placeholder: "Every Stream Deck and phone")]),
        .init("state.get", group: "System", title: "Read button state", summary: "Read a state key, such as one a pack's OSC feedback sets, into a variable", params: [P("key", "State key", .text, required: true), P("default", "If it isn't set", .text)], sideEffect: false),
        .init("state.set", group: "System", title: "Set button state", summary: "Change a state key that deck buttons react to", params: [P("key", "State key", .text, required: true), P("value", "Value", .text)], sideEffect: false),
        // MIDI and OSC
        .init("midi.sendNote", group: "MIDI and OSC", title: "Send note", summary: "Send a MIDI note from the app's virtual port", params: [P("note", "Note", .number, required: true), P("velocity", "Velocity", .number), P("channel", "Channel", .number), P("durationMs", "Length (ms)", .number)], macOnly: true),
        .init("midi.sendCC", group: "MIDI and OSC", title: "Send CC", summary: "Send a MIDI control change", params: [P("cc", "Controller", .number, required: true), P("value", "Value", .number, required: true), P("channel", "Channel", .number)], macOnly: true),
        .init("osc.send", group: "MIDI and OSC", title: "Send OSC", summary: "Send an OSC message over UDP", params: [P("host", "Host", .text, required: true), P("port", "Port", .number, required: true), P("address", "Address", .text, required: true), P("args", "Arguments", .json), P("types", "Argument types", .text)]),
        // Pro Tools' scripting interface (Avid's Pro Tools Scripting SDK), no clicks or keys
        .init("ptsl.selectTracks", group: "Pro Tools SDK", title: "Select tracks", summary: "Select Pro Tools tracks by name through its scripting interface, without clicking. Pro Tools 2023.9 or later", params: [P("tracks", "Track names", .text, required: true, placeholder: "Vox, Gtr L, Gtr R"), P("mode", "Selection", .choice(["Replace", "Add", "Remove"]))]),
        .init("ptsl.trackState", group: "Pro Tools SDK", title: "Set track state", summary: "Mute, solo, record-arm, hide or deactivate Pro Tools tracks by name, VCA masters included, then check that it happened. Pro Tools 2023.12 or later", params: [P("tracks", "Track names", .text, required: true, placeholder: "Drums VCA"), P("state", "State", .choice(PTSL.trackStates.map(\.title)), required: true), P("value", "Turn it", .choice(["On", "Off", "Toggle"]))]),
        .init("ptsl.tracks", group: "Pro Tools SDK", title: "Get tracks", summary: "Read the session's tracks with type, selection, mute and solo, for For each or a condition. Pro Tools 2023.3 or later", params: [P("only", "Only", .choice(["All", "Selected", "Muted", "Soloed", "Hidden", "VCA", "Mix"])), P("saveAs", "Save as", .text, placeholder: "tracks")], sideEffect: false),
        .init("ptsl.bouncePlan", group: "Pro Tools SDK", title: "Plan bounces", summary: "List the files a folder of Pro Tools sessions would print, without opening or changing any. Gives {{plan.summary}} to confirm and a plan for Run bounce queue", params: [P("sessions", "Folder or session", .file, required: true), P("which", "Sessions", .choice(["Newest in each folder", "All"])), P("outputs", "Outputs", .text, placeholder: "Out 1-2"), P("buses", "Stem buses", .text, placeholder: "Drums, Vocals"), P("fileType", "File type", .choice(["WAV", "AIFF"])), P("skipLabel", "Skip folders with this Finder label", .choice(FinderLabel.names)), P("saveAs", "Save as", .text, placeholder: "plan")], defaultTimeoutMs: 60_000, sideEffect: false),
        .init("ptsl.bounceQueue", group: "Pro Tools SDK", title: "Run bounce queue", summary: "Print a plan from Plan bounces with nobody there: open each session, bounce, close it without saving, and go on past a failed bounce. Shows its count as {{bounce.progress}} on deck keys. Pro Tools 2023.3 or later", params: [P("plan", "Plan", .json, required: true, placeholder: "{{plan}}"), P("offline", "Offline", .bool), P("closeOpen", "Save and close the open session first", .bool), P("saveAs", "Save as", .text)], defaultTimeoutMs: 172_800_000),
        .init("logic.bouncePlan", group: "Logic Pro", title: "Plan Logic bounces", summary: "List the bounces a folder of Logic projects would give, without opening or changing any. Gives {{plan.summary}} to confirm and a plan for Run Logic bounce queue", params: [P("projects", "Folder or project", .file, required: true), P("which", "Projects", .choice(["Newest in each folder", "All"])), P("skipLabel", "Skip folders and projects with this Finder label", .choice(FinderLabel.names)), P("saveAs", "Save as", .text, placeholder: "plan")], defaultTimeoutMs: 120_000, sideEffect: false),
        .init("logic.bounceQueue", group: "Logic Pro", title: "Run Logic bounce queue", summary: "Bounce a plan from Plan Logic bounces with nobody there, through Logic's own windows: open each project, bounce, close it without saving, and go on past a project that fails. Needs Logic with no project open. Shows its count as {{bounce.progress}} on deck keys", params: [P("plan", "Plan", .json, required: true, placeholder: "{{plan}}"), P("saveAs", "Save as", .text)], defaultTimeoutMs: 172_800_000, macOnly: true),
        .init("ptsl.nextSession", group: "Pro Tools SDK", title: "Plan next session", summary: "Find the session after the open one, for sessions kept one to a folder, side by side: its {{next.name}}, {{next.file}} and {{next.folder}}, in name order and round to the first after the last. A folder with more than one session is passed over. Nothing is opened. Pro Tools 2023.3 or later", params: [P("skipLabel", "Skip folders with this Finder label", .choice(FinderLabel.names)), P("saveAs", "Save as", .text, placeholder: "next")], sideEffect: false),
        .init("ptsl.session", group: "Pro Tools SDK", title: "Get session info", summary: "Read the open session's name, file, folder, sample rate, bit depth and timecode rate, as {{session.folder}} or {{session.summary}}. Pro Tools 2023.3 or later", params: [P("saveAs", "Save as", .text, placeholder: "session")], sideEffect: false),
        .init("ptsl.send", group: "Pro Tools SDK", title: "Send SDK command", summary: "Send any command from Avid's Pro Tools Scripting SDK, by name or number, with a JSON body. SonicFlow registers and keeps the connection", params: [P("command", "Command", .text, required: true, placeholder: "GetSessionName"), P("body", "Body", .json), P("saveAs", "Save answer as", .text), P("timeoutMs", "Time limit (ms)", .number, placeholder: "5000")]),
        // Image (V2)
        .init("image.find", group: "Image", title: "Find", summary: "Find a control by how it looks", release: "V2"),
        .init("image.click", group: "Image", title: "Click", summary: "Click where an image appears", release: "V2"),
        .init("image.waitFor", group: "Image", title: "Wait for", summary: "Wait for an image to appear", release: "V2"),
    ]

    public static let byName: [String: ActionSpec] = Dictionary(uniqueKeysWithValues: all.map { ($0.name, $0) })
    public static var groups: [String] {
        var seen = Set<String>(); return all.compactMap { seen.insert($0.group).inserted ? $0.group : nil }
    }
    public static func spec(_ name: String) -> ActionSpec? { byName[name] }
}

/// The action reference in docs/actions.md, generated from the catalog so it can't drift.
public enum ActionReference {
    public static func markdown() -> String {
        var out = ["# Action reference", "",
                   "Every step in a macro is one of these actions. Scripts call the same actions through the script API, or directly with `action(name, params)`.",
                   "Generated by `sonicflow-cli actions --markdown`. Do not edit by hand.", ""]
        var groups: [String] = []
        for a in ActionCatalog.all where !groups.contains(a.group) { groups.append(a.group) }
        for g in groups {
            out.append("## \(g)")
            out.append("")
            for a in ActionCatalog.all where a.group == g {
                var tags: [String] = []
                if a.macOnly { tags.append("Mac app") }
                if !a.sideEffect { tags.append("read-only") }
                if a.release != "V1" { tags.append(a.release) }
                out.append("### `\(a.name)` \(a.title)" + (tags.isEmpty ? "" : " (\(tags.joined(separator: ", ")))"))
                out.append("")
                out.append((a.summary.hasSuffix(".") ? a.summary : a.summary + ".") + " Default timeout \(a.defaultTimeoutMs) ms. " + ActionExamples.dryRun(a))
                if let ex = ActionExamples.byName[a.name] { out.append(""); out.append("Example: " + ex) }
                if !a.params.isEmpty {
                    out.append("")
                    out.append("| Setting | Kind | |")
                    out.append("|---|---|---|")
                    for p in a.params {
                        out.append("| `\(p.key)` | \(kindName(p.kind)) | \(p.label)\(p.required ? ", required" : "")\(p.placeholder.map { ", e.g. `\($0)`" } ?? "") |")
                    }
                }
                out.append("")
            }
        }
        return out.joined(separator: "\n")
    }

    public static func kindName(_ k: ActionSpec.ParamKind) -> String {
        switch k {
        case .text: return "text"
        case .multiline: return "text"
        case .number: return "number"
        case .bool: return "true/false"
        case .target: return "control target"
        case .menuPath: return "menu path"
        case .keys: return "key combo"
        case .app: return "bundle ID"
        case .file: return "path"
        case .steps: return "steps"
        case .condition: return "condition"
        case .json: return "JSON"
        case .command: return "command ID"
        case .deck: return "deck ID or name"
        case .streamDeck: return "Stream Deck name"
        case .choice(let c): return c.joined(separator: " / ")
        }
    }
}

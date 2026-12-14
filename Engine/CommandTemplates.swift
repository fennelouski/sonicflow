import Foundation

/// Starting points for a new command, filled in with your app. Each step says what to change.
public struct CommandTemplate: Identifiable, Sendable {
    public var id: String
    public var title: String
    public var summary: String
    let build: @Sendable (_ app: String?) -> (steps: [Step], inputs: [CommandInput])

    /// A new command from this template, for `app` (a bundle ID), named after the template.
    public func make(app: String?) -> Command {
        let (steps, inputs) = build(app)
        var c = Command(name: title, app: app, steps: steps)
        c.inputs = inputs
        return c
    }

    static func step(_ action: String, _ params: [String: JSONValue] = [:], note: String? = nil, target: Target? = nil) -> Step {
        var s = Step(action: action, params)
        s.note = note
        if let target { s.target = target }
        return s
    }
}

public enum CommandTemplates {
    typealias T = CommandTemplate

    public static let all: [CommandTemplate] = [
        T(id: "menu", title: "Choose a menu item", summary: "Bring the app forward and choose one menu item. The simplest command.") { app in
            var steps = [T.step("menu.click", ["path": ["File", "Save"]], note: "Change the path to your menu item, or use Pick on screen.")]
            if let app { steps.insert(T.step("app.activate", ["app": .string(app)]), at: 0); steps[1]["app"] = .string(app) }
            return (steps, [])
        },
        T(id: "keys", title: "Press a shortcut", summary: "Bring the app forward and press its key command, such as Save.") { app in
            var steps = [T.step("keys.press", ["key": "cmd+s"], note: "Change to the shortcut you want. It uses the app's own key command.")]
            if let app { steps.insert(T.step("app.activate", ["app": .string(app)]), at: 0) }
            return (steps, [])
        },
        T(id: "ask", title: "Ask for a name, then type it", summary: "Ask a question when the command runs, then type the answer, such as a track or marker name.") { app in
            var steps = [
                T.step("input.prompt", ["prompt": "Name?", "saveAs": "name"], note: "The answer is {{name}} in later steps."),
                T.step("keys.type", ["text": "{{name}}"]),
                T.step("keys.press", ["key": "return"]),
            ]
            if let app { steps.insert(T.step("app.activate", ["app": .string(app)]), at: 1) }
            return (steps, [])
        },
        T(id: "dialog", title: "Fill in a window and press a button", summary: "Open a window from a menu, wait for it, type into it, press its button and wait for it to close.") { app in
            var steps = [
                T.step("menu.click", ["path": ["File", "Save As…"]], note: "The menu item that opens the window."),
                T.step("wait.window", ["title": "Save As"], note: "The window's title, as it shows on screen."),
                T.step("keys.type", ["text": "{{fileName}}"], note: "Types into the field that has focus. Use Set value to fill a field by its name instead."),
                T.step("ui.click", note: "Use Pick on screen to point at the button.", target: Target(role: "AXButton", label: "Save")),
                T.step("wait.noDialog", [:]),
            ]
            if let app { steps.insert(T.step("app.activate", ["app": .string(app)]), at: 0) }
            return (steps, [CommandInput(key: "fileName", prompt: "File name")])
        },
        T(id: "toggle", title: "Turn a menu setting on or off, and light the key", summary: "Choose a ticked menu item, then save whether it's on, so a deck key's state rule can light up.") { app in
            let path: JSONValue = ["Options", "Loop Playback"]
            var steps = [
                T.step("menu.click", ["path": path], note: "A menu item with a tick, such as Options > Loop Playback in Pro Tools."),
                T.step("menu.isChecked", ["path": path, "saveAs": "on"]),
                T.step("state.set", ["key": "my.loop", "value": "{{on}}"], note: "Give the key a state rule on my.loop to light it while it's on."),
            ]
            if let app { steps.insert(T.step("app.activate", ["app": .string(app)]), at: 0) }
            return (steps, [])
        },
        T(id: "files", title: "Rename every file in a folder", summary: "List the WAV files in a folder and rename each one, such as to put the song name in front.") { _ in
            let steps = [
                T.step("files.list", ["path": "~/Music/Bounces", "pattern": "*.wav", "saveAs": "files"], note: "Change the folder and pattern."),
                T.step("flow.forEach", ["items": "{{files}}", "as": "file", "steps": [
                    ["action": "files.rename", "path": "{{file}}", "to": "{{song}} {{iteration}}.wav"],
                ]]),
                T.step("system.notify", ["message": "Renamed the bounces."]),
            ]
            return (steps, [CommandInput(key: "song", prompt: "Song name")])
        },
    ]

    public static func template(_ id: String) -> CommandTemplate? { all.first { $0.id == id } }
}

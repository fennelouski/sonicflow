import Foundation
import Engine

/// A Model Context Protocol server over stdio, so an AI coding agent (Claude Code, Cursor and others) can
/// read, write, check and dry-run commands in the library. `sonicflow-cli mcp` runs it.
///
/// Messages are JSON-RPC 2.0, one per line. It answers `initialize`, `ping`, `tools/list` and `tools/call`.
/// Writes go to the personal layer through `Library.save`, so each one keeps the version before it in
/// the command's History, and the app reloads them within a couple of seconds.
public final class MCPServer {
    public static let protocolVersion = "2025-06-18"

    public struct Tool {
        public var name: String
        public var description: String
        public var properties: [String: JSONValue]
        public var required: [String]
        public var writes = false

        var json: JSONValue {
            .object([
                "name": .string(name),
                "description": .string(description),
                "inputSchema": .object(["type": .string("object"), "properties": .object(properties),
                                        "required": .array(required.map(JSONValue.string))]),
            ])
        }
    }

    let library: Library
    let readOnly: Bool
    /// Checks one file and returns what `sonicflow-cli lint` prints for it.
    let lint: (URL) -> String
    /// Runs a command without doing anything (`run --dry-run --json`) and returns its JSON.
    let dryRun: (String, [String: String]) -> String
    let actionsReference: () -> String
    let scriptTypes: String

    public init(library: Library, readOnly: Bool = false, lint: @escaping (URL) -> String,
                dryRun: @escaping (String, [String: String]) -> String,
                actionsReference: @escaping () -> String, scriptTypes: String) {
        self.library = library; self.readOnly = readOnly; self.lint = lint; self.dryRun = dryRun
        self.actionsReference = actionsReference; self.scriptTypes = scriptTypes
    }

    static func text(_ description: String) -> JSONValue { .object(["type": .string("string"), "description": .string(description)]) }

    public var tools: [Tool] {
        let all = [
            Tool(name: "list_commands",
                 description: "List the library's commands: ID, name, app, kind (macro or script) and layer (Personal, Team or Pack). Give query to filter by name, ID, app or tag.",
                 properties: ["query": Self.text("Text to filter by. Leave out for every command.")], required: []),
            Tool(name: "read_command",
                 description: "Read a command's file as it is on disk: a .json macro, or a .js script with a /* @command */ header. Pack commands are read-only; save a changed copy with write_command and it overrides the pack's on this Mac.",
                 properties: ["id": Self.text("The command's ID, from list_commands.")], required: ["id"]),
            Tool(name: "search_code",
                 description: "Find text inside commands: menu paths, control names, keys and script lines. Returns where each match is.",
                 properties: ["text": Self.text("The text to look for, such as \"Bounce Mix\".")], required: ["text"]),
            Tool(name: "write_command",
                 description: "Save a command to the personal library, creating it or replacing the personal copy. Give the whole file: JSON for a macro, or JavaScript with a /* @command {\"id\": ..., \"name\": ...} */ header for a script. The version it replaces is kept in the command's History. Returns the lint result for the saved file.",
                 properties: ["file": Self.text("The whole command file."),
                              "format": .object(["type": .string("string"), "enum": .array([.string("json"), .string("js")]),
                                                 "description": .string("json for a macro, js for a script.")])],
                 required: ["file", "format"], writes: true),
            Tool(name: "lint_command",
                 description: "Check a command for problems: unknown actions, missing settings, keys SonicFlow can't press, unknown variables and script errors.",
                 properties: ["id": Self.text("The command's ID.")], required: ["id"]),
            Tool(name: "dry_run",
                 description: "Run a command without pressing anything or touching any app, and return each step's summary and line as JSON. Give inputs for its Ask and Choose steps.",
                 properties: ["id": Self.text("The command's ID or a preset's ID."),
                              "inputs": .object(["type": .string("object"), "description": .string("Input values by key."),
                                                 "additionalProperties": .object(["type": .string("string")])])],
                 required: ["id"]),
            Tool(name: "list_decks",
                 description: "List the library's decks: ID, name, size in rows by columns, app, and layer.",
                 properties: [:], required: []),
            Tool(name: "read_deck",
                 description: "Read a deck's JSON file: its size and keys. Each key has a position counted from 0, left to right then top to bottom, a label, and a commandID, a subDeckID to open another deck, or both empty for a blank key.",
                 properties: ["id": Self.text("The deck's ID, from list_decks.")], required: ["id"]),
            Tool(name: "write_deck",
                 description: "Save a deck to the personal library, creating it or replacing the personal copy. Give the whole JSON file, shaped like read_deck's: id, name, rows, columns and buttons. Returns the lint result, which says if a key is outside the grid or two share a position.",
                 properties: ["file": Self.text("The whole deck file, as JSON.")], required: ["file"], writes: true),
            Tool(name: "describe_actions",
                 description: "The reference for every built-in action a macro step can use, with its settings, as Markdown.",
                 properties: [:], required: []),
            Tool(name: "script_api",
                 description: "The TypeScript declarations of the script API (ui, keys, menu, proTools and the rest), for writing .js commands.",
                 properties: [:], required: []),
        ]
        return readOnly ? all.filter { !$0.writes } : all
    }

    // MARK: Protocol

    /// Handles one line from the client. Returns the reply line, or nil for a notification.
    public func handle(line: String) -> String? {
        let message: JSONValue
        do { message = try JSONValue.decode(line) } catch {
            return reply(id: .null, error: (-32700, "That line isn't JSON."))
        }
        guard let o = message.objectValue, let method = o["method"]?.stringValue else {
            return reply(id: message.objectValue?["id"] ?? .null, error: (-32600, "A request needs a method."))
        }
        // Notifications have no id and get no answer.
        guard let id = o["id"] else { return nil }
        let params = o["params"]?.objectValue ?? [:]
        switch method {
        case "initialize":
            let asked = params["protocolVersion"]?.stringValue
            return reply(id: id, result: .object([
                "protocolVersion": .string(asked ?? Self.protocolVersion),
                "capabilities": .object(["tools": .object([:])]),
                "serverInfo": .object(["name": .string("sonicflow"), "version": .string(AppInfo.version)]),
                "instructions": .string("SonicFlow's command library. Read a similar command before writing one, use describe_actions or script_api for what steps can do, and lint_command and dry_run after every write_command."),
            ]))
        case "ping":
            return reply(id: id, result: .object([:]))
        case "tools/list":
            return reply(id: id, result: .object(["tools": .array(tools.map(\.json))]))
        case "tools/call":
            guard let name = params["name"]?.stringValue else { return reply(id: id, error: (-32602, "tools/call needs a tool name.")) }
            let args = params["arguments"]?.objectValue ?? [:]
            guard tools.contains(where: { $0.name == name }) else {
                return reply(id: id, error: (-32602, readOnly && name == "write_command" ? "This server was started with --read-only." : "There's no tool called \(name)."))
            }
            let (text, isError) = call(name, args)
            return reply(id: id, result: .object(["content": .array([.object(["type": .string("text"), "text": .string(text)])]),
                                                  "isError": .bool(isError)]))
        default:
            return reply(id: id, error: (-32601, "SonicFlow doesn't answer \(method)."))
        }
    }

    func reply(id: JSONValue, result: JSONValue) -> String {
        line(.object(["jsonrpc": .string("2.0"), "id": id, "result": result]))
    }

    func reply(id: JSONValue, error: (Int, String)) -> String {
        line(.object(["jsonrpc": .string("2.0"), "id": id,
                      "error": .object(["code": .number(Double(error.0)), "message": .string(error.1)])]))
    }

    func line(_ v: JSONValue) -> String { (try? JSONValue.encodeString(v, pretty: false)) ?? "{}" }

    // MARK: Tools

    func call(_ name: String, _ args: [String: JSONValue]) -> (String, Bool) {
        switch name {
        case "list_commands":
            let q = args["query"]?.stringValue?.lowercased() ?? ""
            let rows = library.commands.values.sorted { $0.value.name.localizedCaseInsensitiveCompare($1.value.name) == .orderedAscending }
                .filter { item in
                    guard !q.isEmpty else { return true }
                    let c = item.value
                    return ([c.id, c.name, c.app ?? ""] + (c.tags ?? [])).contains { $0.lowercased().contains(q) }
                }
                .map { item -> String in
                    let c = item.value
                    return "\(c.id)\t\(c.name)\t\(c.app.map(AppNames.display) ?? "any app")\t\(c.kind.isScript ? "script" : "macro")\t\(item.layer)"
                }
            if rows.isEmpty { return (q.isEmpty ? "The library has no commands." : "No command matches \"\(q)\".", false) }
            let table = (["id\tname\tapp\tkind\tlayer"] + rows).joined(separator: "\n")
            return (table, false)

        case "read_command":
            guard let id = args["id"]?.stringValue, let item = library.commands[id] else {
                return ("There's no command with that ID. list_commands shows them.", true)
            }
            let text = (try? String(contentsOf: item.url, encoding: .utf8)) ?? ((try? CommandFile.serialize(item.value)) ?? "")
            return ("Layer: \(item.layer)\(item.layer == .personal ? "" : " (read-only)")\nFile: \(item.url.lastPathComponent)\n\n\(text)", false)

        case "search_code":
            guard let q = args["text"]?.stringValue, !q.isEmpty else { return ("Give some text to look for.", true) }
            let hits = library.searchCode(q)
            if hits.isEmpty { return ("No command has \"\(q)\" in its steps or code.", false) }
            return (hits.map { "\($0.commandName) (\($0.commandID)), \($0.location): \($0.snippet)" }.joined(separator: "\n"), false)

        case "write_command":
            guard let file = args["file"]?.stringValue, let format = args["format"]?.stringValue, ["json", "js"].contains(format) else {
                return ("Give the whole file and its format, json or js.", true)
            }
            let command: Command
            do { command = try CommandFile.parse(file, isScript: format == "js") } catch {
                return ("The file can't be read as a \(format == "js" ? "script" : "macro") command: \(error)", true)
            }
            guard !command.id.isEmpty, !command.id.contains("/"), !command.id.hasPrefix(".") else {
                return ("The command needs an ID made of letters, digits, dots and dashes.", true)
            }
            let before = library.commands[command.id]
            let url: URL
            do { url = try library.save(command, to: .personal) } catch { return ("Couldn't save it: \(error.localizedDescription)", true) }
            var note = before == nil ? "Created \(command.name) (\(command.id))." : "Saved \(command.name) (\(command.id))."
            if let b = before, b.layer != .personal { note += " It overrides the \(b.layer) copy on this Mac." }
            else if before != nil { note += " The version before is in its History." }
            return ("\(note)\n\n\(lint(url))", false)

        case "lint_command":
            guard let id = args["id"]?.stringValue, let item = library.commands[id] else {
                return ("There's no command with that ID. list_commands shows them.", true)
            }
            return (lint(item.url), false)

        case "dry_run":
            guard let id = args["id"]?.stringValue, !id.isEmpty else { return ("Give a command ID.", true) }
            var inputs: [String: String] = [:]
            for (k, v) in args["inputs"]?.objectValue ?? [:] { inputs[k] = v.stringValue ?? v.description }
            return (dryRun(id, inputs), false)

        case "list_decks":
            let rows = library.decks.values.sorted { $0.value.name.localizedCaseInsensitiveCompare($1.value.name) == .orderedAscending }
                .map { item -> String in
                    let d = item.value
                    return "\(d.id)\t\(d.name)\t\(d.rows)x\(d.columns)\t\(d.app.map(AppNames.display) ?? "any app")\t\(item.layer)"
                }
            if rows.isEmpty { return ("The library has no decks.", false) }
            return ((["id\tname\tsize\tapp\tlayer"] + rows).joined(separator: "\n"), false)

        case "read_deck":
            guard let id = args["id"]?.stringValue, let item = library.decks[id] else {
                return ("There's no deck with that ID. list_decks shows them.", true)
            }
            let text = (try? String(contentsOf: item.url, encoding: .utf8)) ?? ""
            return ("Layer: \(item.layer)\(item.layer == .personal ? "" : " (read-only)")\nFile: \(item.url.lastPathComponent)\n\n\(text)", false)

        case "write_deck":
            guard let file = args["file"]?.stringValue else { return ("Give the whole deck file as JSON.", true) }
            let deck: Deck
            do {
                // Hand-written decks may leave out the schema version and an empty key list.
                var json = try JSONValue.decode(file).objectValue ?? [:]
                if json["schemaVersion"] == nil { json["schemaVersion"] = .number(1) }
                if json["buttons"] == nil { json["buttons"] = .array([]) }
                deck = try JSONDecoder().decode(Deck.self, from: JSONValue.encode(.object(json)))
            } catch {
                return ("The file can't be read as a deck: \(error)", true)
            }
            guard !deck.id.isEmpty, !deck.id.contains("/"), !deck.id.hasPrefix("."), deck.rows > 0, deck.columns > 0 else {
                return ("The deck needs an ID made of letters, digits, dots and dashes, and at least one row and column.", true)
            }
            let before = library.decks[deck.id]
            let url: URL
            do { url = try library.save(deck, to: .personal) } catch { return ("Couldn't save it: \(error.localizedDescription)", true) }
            var note = before == nil ? "Created the deck \(deck.name) (\(deck.id))." : "Saved the deck \(deck.name) (\(deck.id))."
            if let b = before, b.layer != .personal { note += " It overrides the \(b.layer) copy on this Mac." }
            let missing = deck.buttons.compactMap(\.commandID).filter { library.command(String($0.split(separator: "#").first ?? "")) == nil }
            if !missing.isEmpty { note += " These keys' commands aren't in the library: \(missing.joined(separator: ", "))." }
            return ("\(note)\n\n\(lint(url))", false)

        case "describe_actions":
            return (actionsReference(), false)

        case "script_api":
            return (scriptTypes, false)

        default:
            return ("There's no tool called \(name).", true)
        }
    }

    // MARK: Running

    /// Reads requests from standard input and writes replies to standard output until input ends.
    public func serve(input: FileHandle = .standardInput, output: FileHandle = .standardOutput) {
        while let l = readLine(strippingNewline: true) {
            let trimmed = l.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty, let out = handle(line: trimmed) else { continue }
            output.write(Data((out + "\n").utf8))
        }
    }
}

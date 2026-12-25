import Foundation
import Engine
import Actions
import ScriptAPI
import Core
import Server
import Themes
import Triggers

// sonicflow-cli: run, check and serve commands from a terminal. Useful for CI, for packs and for headless rooms.

let usage = """
Usage: sonicflow-cli <command> [options]

Commands:
  list                       List commands and decks in the library
  grep <text>                Find text inside commands: menu paths, controls, keys and script lines
  run <id|file> [--dry-run] [--from N] [--input key=value ...] [--json]
                             Run a command by ID or from a .json/.js file. --json prints one JSON object:
                             status, steps, log, failure and the command's variables, for shell scripts
                             --input also answers Ask and Choose steps that save under that name.
  lint [paths ...]           Check command files for errors (defaults to the library)
  log [--limit N]            Show recent runs
  report [run ID] [--with-command]
                             Print a run (the last failed one by default) as Markdown to paste into a bug report
  serve [--port N] [--pair] [--osc-port N] [--room NAME] [--app APP]
                             Serve phone and tablet surfaces. --pair prints a pairing code.
                             --osc-port also listens for OSC triggers.
                             --app shows that app's decks first on phones, as if it were in front.
  osc-check [app]            Check that apps reached over OSC, such as Live with AbletonOSC, are answering
  ptsl [Command] [JSON]      Send a command to Pro Tools' scripting interface and print the answer; no command lists them
  themes                     List themes and contrast warnings
  pack-import <file>         Install a pack. Shows what it contains and the permissions it uses.
  pack-diff <file or folder> Show what installing this pack would change against the copy installed,
                             including your triggers, decks and presets that use commands it removes
  pack-export <file> --id ID --name NAME [--deck ID ...] [--surface ID ...] [--command ID ...]
                             Write a pack with these decks and commands (and what they use)
  import-applescript <file> [--name NAME]
                             Convert an AppleScript into a command in the personal library
  make-deck (--tag TAG | <command IDs ...>) [--name NAME] [--rows N] [--columns N]
                             Make a deck in the personal library with a key per command, paged with More
  pack-index <pack folders or files ...> --out DIR [--name NAME]
                             Write DIR/index.json and the pack files, for publishing a pack index
  packs [query] --index URL  Search a pack index (or set SONICFLOW_PACK_INDEX)
  pack-get <id> --index URL  Download a pack from an index, check it, show it and install it
  import-soundflow <file> [--name NAME]
                             Make a script command from a SoundFlow script and list calls that won't run yet
  actions [--markdown]       List every built-in action and its settings
  mcp [--read-only]          Serve the library to an AI coding agent over MCP (stdio): list, read, search,
                             write, lint and dry-run commands. --read-only leaves out writing.
  to-script <command ID>     Print a macro as a script that runs the same steps
  probe [id|all] [--out dir]  Record what a DAW's menus and windows show, for the first run on a real Mac; with no id, list the probes
  check-shortcuts <probe.json> [pack folder]
                             List what the shortcuts your commands press are called in the app's own menus, from a
                             menus probe; with a pack folder, check that pack instead of your library
  compatibility [packs dir]  Print the compatibility table for a folder of packs (default: ./Packs)

Options:
  --library <path>           Library folder (default: \(Library.defaultRoot.path)), or set SONICFLOW_LIBRARY
"""

final class TerminalHost: AutomationHost, @unchecked Sendable {
    #if os(macOS)
    /// Versions, held keys, screenshots and saving before destructive commands work as they do in the app.
    private let mac = MacHost()
    func appVersion(_ bundleID: String) -> String? { mac.appVersion(bundleID) }
    func releaseHeldInputs() { mac.releaseHeldInputs() }
    func menuShortcuts(app: String) -> [MenuShortcut]? { mac.menuShortcuts(app: app) }
    func captureFailureScreenshot(app: String?, to url: URL) -> Bool { mac.captureFailureScreenshot(app: app, to: url) }
    func prepareForDestructiveCommand(app: String?) async { await mac.prepareForDestructiveCommand(app: app) }
    #endif
    /// Set once the workspace exists, so Show deck steps reach paired phones under `serve`.
    var showOnPhones: ((String, String?) throws -> String)?
    func showDeck(_ deck: String, on device: String?) async throws -> String {
        guard let show = showOnPhones else { throw AutomationError.invalidStep("Decks can only be shown from the SonicFlow app or sonicflow-cli serve.") }
        return try show(deck, device)
    }
    var roomName: String?
    func machineVariables() -> [String: JSONValue] {
        ["room": .string(roomName ?? ProcessInfo.processInfo.environment["SONICFLOW_ROOM"] ?? MachineName.network)]
    }
    /// `--input key=value` answers, which also answer Ask and Choose steps that save under that key, so a run
    /// needs no one at the keyboard.
    var answers: [String: String] = [:]
    func prompt(_ input: CommandInput, commandName: String) async throws -> JSONValue {
        if let given = answers[input.key] {
            switch input.type {
            case .number: return Double(given).map(JSONValue.number) ?? .string(given)
            case .bool: return .bool(["y", "yes", "true", "1"].contains(given.lowercased()))
            default: return .string(given)
            }
        }
        let hint = input.defaultValue.map { " [\($0.stringValue ?? "")]" } ?? ""
        FileHandle.standardError.write("\(commandName): \(input.prompt)\(hint) ".data(using: .utf8)!)
        guard let line = readLine() else { throw AutomationError.cancelledByUser }
        if line.isEmpty, let d = input.defaultValue { return d }
        switch input.type {
        case .number: return Double(line).map(JSONValue.number) ?? .string(line)
        case .bool: return .bool(["y", "yes", "true", "1"].contains(line.lowercased()))
        default: return .string(line)
        }
    }
}

setvbuf(stdout, nil, _IOLBF, 0)
var args = Array(CommandLine.arguments.dropFirst())
func option(_ name: String) -> String? {
    guard let i = args.firstIndex(of: name), i + 1 < args.count else { return nil }
    let v = args[i + 1]; args.removeSubrange(i...(i + 1)); return v
}
func flag(_ name: String) -> Bool {
    guard let i = args.firstIndex(of: name) else { return false }
    args.remove(at: i); return true
}
/// Waits for async work while the main run loop runs. Steps that need the main thread, such as reading the clipboard,
/// would otherwise never finish, and macOS wouldn't update which apps are open.
func waitRunningMainLoop(_ sem: DispatchSemaphore) {
    while sem.wait(timeout: .now()) == .timedOut {
        if !RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.01)) { usleep(5000) }
    }
}
func fail(_ message: String) -> Never {
    FileHandle.standardError.write((message + "\n").data(using: .utf8)!)
    exit(1)
}

let root = option("--library").map { URL(fileURLWithPath: ($0 as NSString).expandingTildeInPath) } ?? Library.defaultRoot
guard let verb = args.first else { print(usage); exit(0) }
args.removeFirst()

if verb == "actions" {
    if args.contains("--markdown") {
        print(ActionReference.markdown())
    } else {
        for a in ActionCatalog.all { print("\(a.name.padding(toLength: 24, withPad: " ", startingAt: 0)) \(a.summary)\(a.release == "V1" ? "" : " (\(a.release))")") }
    }
    exit(0)
}

let workspace: Workspace
let terminalHost = TerminalHost()
do {
    workspace = try Workspace(root: root, host: terminalHost, registerPlatformActions: { registry in
        #if os(macOS)
        MacActions.register(registry)
        #endif
    })
} catch { fail("Can't open the library at \(root.path): \(error)") }
#if os(macOS)
workspace.engine.scriptRunner = JSRunner()
#endif
terminalHost.showOnPhones = { [unowned workspace] ref, device in try workspace.showOnPhones(ref, device: device) }
let library = workspace.library

switch verb {
case "mcp":
    // Lint and dry runs go through this same program, so they print exactly what the terminal would.
    let me = Bundle.main.executableURL ?? URL(fileURLWithPath: CommandLine.arguments[0])
    func runSelf(_ arguments: [String]) -> String {
        let p = Process()
        p.executableURL = me
        p.arguments = arguments + ["--library", root.path]
        let pipe = Pipe()
        p.standardOutput = pipe; p.standardError = pipe
        p.standardInput = FileHandle.nullDevice
        do { try p.run() } catch { return "Couldn't run sonicflow-cli: \(error.localizedDescription)" }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    }
    let server = MCPServer(library: library, readOnly: flag("--read-only"),
                           lint: { runSelf(["lint", $0.path]) },
                           dryRun: { id, inputs in runSelf(["run", id, "--dry-run", "--json"] + inputs.sorted { $0.key < $1.key }.flatMap { ["--input", "\($0.key)=\($0.value)"] }) },
                           actionsReference: { ActionReference.markdown() },
                           scriptTypes: ScriptTypes.definitions)
    FileHandle.standardError.write(Data("SonicFlow MCP server on stdio, library \(root.path)\n".utf8))
    server.serve()
    exit(0)

case "grep":
    let q = args.filter { !$0.hasPrefix("--") }.joined(separator: " ")
    guard !q.isEmpty else { fail("Give some text to look for, such as: sonicflow-cli grep \"Bounce Mix\"") }
    let hits = library.searchCode(q)
    if hits.isEmpty { print("No command has \"\(q)\" in its steps or code."); exit(1) }
    for h in hits { print("\(h.commandName) (\(h.commandID)), \(h.location): \(h.snippet)") }

case "list":
    for c in library.commands.values.map(\.value).sorted(by: { $0.name < $1.name }) {
        print("\(c.id)  \(c.name)\(c.app.map { "  (\(AppNames.display($0)))" } ?? "")")
    }
    for d in library.decks.values.map(\.value).sorted(by: { $0.name < $1.name }) {
        print("deck \(d.id)  \(d.name)  \(d.rows)x\(d.columns)")
    }
    for e in library.loadErrors { print("error \(e.url.lastPathComponent): \(e.message)") }

case "run":
    guard let target = args.first else { fail("Name a command ID or file.") }
    args.removeFirst()
    let dry = flag("--dry-run")
    var inputs: [String: JSONValue] = [:]
    while let kv = option("--input") {
        let parts = kv.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
        if parts.count == 2 {
            inputs[parts[0]] = Double(parts[1]).map(JSONValue.number) ?? .string(parts[1])
            terminalHost.answers[parts[0]] = parts[1]
        }
    }
    let command: Command
    if FileManager.default.fileExists(atPath: target) {
        do { command = try CommandFile.load(URL(fileURLWithPath: target)) } catch { fail("\(target): \(error)") }
    } else if case .success(let (c, presetInputs)) = workspace.engine.resolveRef(target) {
        command = c
        inputs = presetInputs.merging(inputs) { _, given in given }
    } else if let hit = library.search(target).first(where: { $0.kind == .command || $0.kind == .preset }),
              case .success(let (c, presetInputs)) = workspace.engine.resolveRef(hit.id) {
        command = c
        inputs = presetInputs.merging(inputs) { _, given in given }
    } else if case .failure(let e) = workspace.engine.resolveRef(target), case .presetNotFound = e {
        fail(e.userMessage)
    } else {
        fail("No command matches \(target).")
    }
    let json = flag("--json")
    workspace.engine.onEvent = { event in
        if json { return }
        switch event {
        case .stepFinished(_, let s):
            let mark = ["passed": "ok  ", "failed": "FAIL", "skipped": "skip", "dry": "dry "][s.status.rawValue] ?? "    "
            print("\(mark) \(s.index). \(s.summary)\(s.attempts > 1 ? " (\(s.attempts) tries)" : "")  \(s.durationMs)ms")
            if let m = s.message, s.status != .passed { print("     \(m)") }
            if let sg = s.suggestion, s.status == .failed { print("     \(sg)") }
        default: break
        }
    }
    let sem = DispatchSemaphore(value: 0)
    let box = ResultBox()
    let reviewed = flag("--reviewed")
    let from = option("--from").map { Int($0) ?? { fail("--from takes a step number, such as --from 3.") }() }
    Task {
        box.record = await workspace.engine.run(command, options: RunOptions(dryRun: dry, inputs: inputs, trigger: "CLI", reviewed: reviewed,
                                                                              startAtStep: from, returnVariables: json))
        sem.signal()
    }
    waitRunningMainLoop(sem)
    let r = box.record!
    let ok = r.status == .passed || r.status == .passedWithErrors
    if json {
        var out: [String: JSONValue] = [
            "command": .string(r.commandID), "name": .string(r.commandName), "status": .string(r.status.rawValue),
            "headline": .string(r.headline), "durationMs": .number(Double(r.durationMs)), "dryRun": .bool(r.dryRun),
            "log": .array(r.messages.map(JSONValue.string)),
            "steps": .array(r.steps.map { s in
                var o: [String: JSONValue] = ["index": .string(s.index), "action": .string(s.action), "summary": .string(s.summary),
                                              "status": .string(s.status.rawValue), "durationMs": .number(Double(s.durationMs))]
                if let m = s.message { o["message"] = .string(m) }
                if let l = s.line { o["line"] = .number(Double(l)) }
                return .object(o)
            }),
            "variables": .object(r.variables ?? [:]),
        ]
        if let f = r.failure {
            var o: [String: JSONValue] = ["step": .string(f.stepIndex), "message": .string(f.message), "suggestion": .string(f.suggestion)]
            if let near = f.nearby, !near.isEmpty { o["nearby"] = .array(near.map { $0.toJSON() }) }
            out["failure"] = .object(o)
        }
        print((try? JSONValue.encodeString(.object(out))) ?? "{}")
        exit(ok ? 0 : 2)
    }
    for m in r.messages { print("log  \(m)") }
    print("\(r.commandName): \(r.status.rawValue). \(r.headline). \(r.durationMs)ms")
    if let f = r.failure {
        print(f.message); print(f.suggestion)
        if let near = f.nearby, !near.isEmpty { print("In the window instead: " + StepRepair.sentence(near)) }
    }
    exit(ok ? 0 : 2)

case "probe":
    let outDir = URL(fileURLWithPath: (option("--out") ?? "probes") as String)
    let ids = args.filter { !$0.hasPrefix("--") }
    if ids.isEmpty {
        print("Probes record what a DAW shows, for the first run on a real Mac. Each opens, reads and closes; none changes a session.")
        for p in Probe.all {
            print("\(p.id.padding(toLength: 22, withPad: " ", startingAt: 0)) \(p.title)")
            for a in p.answers { print(String(repeating: " ", count: 23) + a) }
        }
        print("\nRun one with: sonicflow-cli probe <id> [--out folder], or all of them with: sonicflow-cli probe all")
        exit(0)
    }
    let chosen = ids == ["all"] ? Probe.all : ids.map { id in Probe.named(id) ?? { fail("No probe called \(id). Run sonicflow-cli probe to list them.") }() }
    do { try FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true) } catch { fail("Can't make \(outDir.path): \(error)") }
    var anyRecorded = false
    for probe in chosen {
        let sem = DispatchSemaphore(value: 0)
        let box = ResultBox()
        Task {
            box.record = await workspace.engine.run(probe.command, options: RunOptions(trigger: "Probe", reviewed: true, returnVariables: true))
            sem.signal()
        }
        waitRunningMainLoop(sem)
        let r = box.record!
        let problems = r.steps.filter { $0.status == .failed }.map { "\($0.index). \($0.summary): \($0.message ?? "stopped")" }
        let report = ProbeReport(probe: probe, appVersion: terminalHost.appVersion(probe.app), variables: r.variables ?? [:], problems: problems)
        let json = outDir.appendingPathComponent("\(probe.id).json"), md = outDir.appendingPathComponent("\(probe.id).md")
        try? JSONValue.encode(report.json).write(to: json)
        try? report.markdown().write(to: md, atomically: true, encoding: .utf8)
        anyRecorded = anyRecorded || !report.captures.isEmpty
        print("\(probe.id): \(report.captures.count) of \(probe.steps.compactMap { $0["saveAs"] }.count) recorded\(problems.isEmpty ? "" : ", \(problems.count) step\(problems.count == 1 ? "" : "s") stopped"). \(md.path)")
    }
    if !anyRecorded {
        print("Nothing was recorded. Probes read the DAW's windows and menus, so they need a Mac with the app open and Accessibility allowed for SonicFlow.")
        exit(2)
    }
    exit(0)

case "lint":
    var urls: [URL] = args.map { URL(fileURLWithPath: $0) }
    if urls.isEmpty { urls = [library.personalURL.appendingPathComponent("commands")] }
    var files: [URL] = []
    for u in urls {
        var isDir: ObjCBool = false
        if FileManager.default.fileExists(atPath: u.path, isDirectory: &isDir), isDir.boolValue {
            let e = FileManager.default.enumerator(at: u, includingPropertiesForKeys: nil)
            while let f = e?.nextObject() as? URL {
                if ["json", "js"].contains(f.pathExtension) { files.append(f) }
            }
        } else { files.append(u) }
    }
    var problems = 0
    for f in files {
        if f.lastPathComponent == "pack.json" {
            // A pack's suggested shortcuts must parse and run one of the pack's own commands.
            do {
                let m = try JSONDecoder().decode(PackManifest.self, from: Data(contentsOf: f))
                let dir = f.deletingLastPathComponent().appendingPathComponent("commands")
                let ids = Set(((try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []).compactMap { try? CommandFile.load($0).id })
                for (i, s) in (m.shortcuts ?? []).enumerated() {
                    if KeyChord(parsing: s.key) == nil { print("\(m.id) pack.json: shortcut \(i + 1) (\(s.key)) isn't a shortcut."); problems += 1 }
                    if !ids.contains(s.commandID) { print("\(m.id) pack.json: shortcut \(i + 1) runs \(s.commandID), which isn't in the pack."); problems += 1 }
                }
                for t in PackIndex.tagProblems(m.tags) { print("\(m.id) pack.json: \(t)"); problems += 1 }
                for p in StateWatch.problems(m.stateWatches ?? []) { print("\(m.id) pack.json: \(p)"); problems += 1 }
                if let f = m.oscFeedback { for p in OSCFeedback.problems(f) { print("\(m.id) pack.json: \(p)"); problems += 1 } }
                let commands = ((try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []).compactMap { try? CommandFile.load($0) }
                for p in KeyClash.problems(commands) { print("\(m.id): \(p)"); problems += 1 }
                if let changes = m.changes, !changes.contains(where: { $0.version == m.version }) {
                    print("\(m.id) pack.json: version is \(m.version) but changes has no entry for it. Say what's new, so people see it before they update."); problems += 1
                }
                for (i, c) in (m.changes ?? []).enumerated() where c.notes.isEmpty || c.notes.contains(where: { $0.trimmingCharacters(in: .whitespaces).isEmpty }) {
                    print("\(m.id) pack.json: changes entry \(i + 1) (\(c.version)) has an empty note."); problems += 1
                }
            } catch {
                print("\(f.path): \(error.localizedDescription)"); problems += 1
            }
            continue
        }
        if f.lastPathComponent == "fixes.json" {
            do {
                for (i, fix) in try LabelFix.load(f).enumerated() {
                    let where_ = "\(f.lastPathComponent): fix \(i + 1)"
                    if fix.app.isEmpty || fix.from.trimmingCharacters(in: .whitespaces).isEmpty || fix.to.trimmingCharacters(in: .whitespaces).isEmpty {
                        print("\(where_) needs an app, a from label and a to label."); problems += 1
                    } else if fix.from == fix.to {
                        print("\(where_) renames \"\(fix.from)\" to itself."); problems += 1
                    }
                    if let v = fix.versions, !v.isEmpty, !VersionRequirement.isValid(v) {
                        print("\(where_) has a version range SonicFlow can't read: \(v). Use one like >=2024.10."); problems += 1
                    }
                }
            } catch {
                print("\(f.lastPathComponent): \(error.localizedDescription)"); problems += 1
            }
            continue
        }
        if f.deletingLastPathComponent().lastPathComponent == "decks" {
            do {
                let d = try JSONDecoder().decode(Deck.self, from: Data(contentsOf: f))
                var seen = Set<Int>()
                for b in d.buttons {
                    if b.position < 0 || b.position >= d.rows * d.columns {
                        print("\(f.lastPathComponent): key \(b.label.isEmpty ? b.id : b.label) is at \(b.position + 1), outside the \(d.rows) by \(d.columns) grid."); problems += 1
                    }
                    if !seen.insert(b.position).inserted { print("\(f.lastPathComponent): two keys are at position \(b.position + 1)."); problems += 1 }
                }
                // In a pack, an SF Symbol name must be one SonicFlow knows, so a typo doesn't ship as a blank key.
                let inPack = FileManager.default.fileExists(atPath: f.deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("pack.json").path)
                for b in d.buttons where inPack {
                    guard let icon = b.icon, icon.hasPrefix("sf:") else { continue }
                    let name = String(icon.dropFirst(3))
                    if !SFSymbols.known.contains(name) {
                        let hint = SFSymbols.suggestion(for: name).map { " Did you mean sf:\($0)?" } ?? " Check the name in Apple's SF Symbols app, then add it to Engine/SFSymbols.swift."
                        print("\(f.lastPathComponent): key \(b.label) has icon \(icon), which isn't a symbol SonicFlow knows.\(hint)"); problems += 1
                    }
                }
                if d.list != nil {
                    let dir = f.deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("commands")
                    let local = Set(((try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []).compactMap { try? CommandFile.load($0).id })
                    for p in d.listProblems(commandExists: { local.contains($0) || library.command($0) != nil }) {
                        print("\(f.lastPathComponent): \(p)"); problems += 1
                    }
                    if let l = d.list, let c = commandNamed(l.commandID, near: f) {
                        for p in l.unfilledInputProblems(c, where: "\(d.name)'s list") { print("\(f.lastPathComponent): \(p)"); problems += 1 }
                    }
                    if let icon = d.list?.icon, inPack, icon.hasPrefix("sf:"), !SFSymbols.known.contains(String(icon.dropFirst(3))) {
                        print("\(f.lastPathComponent): the list's icon \(icon) isn't a symbol SonicFlow knows."); problems += 1
                    }
                }
            } catch {
                let why: String
                switch error as? DecodingError {
                case .keyNotFound(let key, let ctx)?: why = "it needs \"\(key.stringValue)\"" + (ctx.codingPath.isEmpty ? "" : " in " + ctx.codingPath.map { $0.intValue.map { "key \($0 + 1)" } ?? $0.stringValue }.joined(separator: " "))
                case .typeMismatch(_, let ctx)?, .valueNotFound(_, let ctx)?: why = "\(ctx.codingPath.map(\.stringValue).joined(separator: ".")) has the wrong kind of value"
                default: why = "it isn't valid JSON"
                }
                print("\(f.lastPathComponent): this deck can't be read: \(why)."); problems += 1
            }
            continue
        }
        if f.deletingLastPathComponent().lastPathComponent == "surfaces" {
            do {
                let s = try JSONDecoder().decode(Surface.self, from: Data(contentsOf: f))
                // Commands in the same pack or library folder, or anywhere in the library.
                let dir = f.deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("commands")
                let local = Set(((try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []).compactMap { try? CommandFile.load($0).id })
                let pack = f.deletingLastPathComponent().deletingLastPathComponent()
                let localDecks = Set(((try? FileManager.default.contentsOfDirectory(at: pack.appendingPathComponent("decks"), includingPropertiesForKeys: nil)) ?? [])
                    .compactMap { try? JSONDecoder().decode(Deck.self, from: Data(contentsOf: $0)).id })
                let localSurfaces = Set(((try? FileManager.default.contentsOfDirectory(at: f.deletingLastPathComponent(), includingPropertiesForKeys: nil)) ?? [])
                    .compactMap { try? JSONDecoder().decode(Surface.self, from: Data(contentsOf: $0)).id })
                let opensExists: (String) -> Bool = { o in
                    if o.hasPrefix("surface:") { let id = String(o.dropFirst(8)); return localSurfaces.contains(id) || library.surfaces[id] != nil }
                    return localDecks.contains(o) || library.deck(o) != nil
                }
                for p in s.problems(commandExists: { local.contains($0) || library.command($0) != nil }, opensExists: opensExists) {
                    print("\(f.lastPathComponent): \(p)"); problems += 1
                }
                for it in s.items where it.kind == .list {
                    if let l = it.list, let c = commandNamed(l.commandID, near: f) {
                        for p in l.unfilledInputProblems(c, where: "The list \(it.label.isEmpty ? it.id : it.label)") { print("\(f.lastPathComponent): \(p)"); problems += 1 }
                    }
                }
            } catch {
                print("\(f.lastPathComponent): this surface can't be read: \(error.localizedDescription)"); problems += 1
            }
            continue
        }
        do {
            let c = try CommandFile.load(f)
            var seenPresets = Set<String>()
            for preset in c.presets {
                if !seenPresets.insert(preset.key.lowercased()).inserted {
                    print("\(f.lastPathComponent): two presets are called \"\(preset.key)\".")
                    problems += 1
                }
                for key in preset.inputs.keys.sorted() where !c.inputs.contains(where: { $0.key == key }) {
                    print("\(f.lastPathComponent): preset \"\(preset.name)\" sets \(key), which isn't one of the command's inputs.")
                    problems += 1
                }
            }
            if case .script(let source) = c.kind {
                for p in ScriptCheck.check(source, index: ScriptTypes.completions, actions: Set(ActionCatalog.all.map(\.name)), inputs: c.inputs.map(\.key)) {
                    print("\(f.lastPathComponent): \(p)")
                    problems += 1
                }
            }
            // A near miss is a problem. Any other unknown name may be a per-Mac variable, which only the Mac app
            // knows, so outside a pack it's a note that doesn't fail the lint.
            let inPack = FileManager.default.fileExists(atPath: f.deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("pack.json").path)
            for u in VariableScope.unknown(in: c, extra: Set(terminalHost.machineVariables().keys)) {
                if u.suggestion != nil || inPack { print("\(f.lastPathComponent): \(u.message)"); problems += 1 }
                else { print("\(f.lastPathComponent): note: \(u.message)") }
            }
            for (i, s) in c.allSteps.enumerated() {
                if let v = s.appVersions, !VersionRequirement.isValid(v) {
                    print("\(f.lastPathComponent): step \(i + 1)'s app versions (\(v)) aren't a version range such as \"<13\" or \">=12.3\".")
                    problems += 1
                }
                // A key that doesn't parse would only fail on a Mac, when the command runs.
                if s.action == "keys.press", let k = s["key"]?.stringValue ?? s["keys"]?.stringValue, !k.contains("{{"), KeyChord(parsing: k)?.isPressable != true {
                    print("\(f.lastPathComponent): step \(i + 1) presses \(k), which isn't a shortcut SonicFlow can press. Write it like cmd+shift+s.")
                    problems += 1
                }
                if let spec = ActionCatalog.byName[s.action] {
                    for p in spec.params where p.required && s.json[p.key] == nil && !(p.key == "target" && s.target != nil) {
                        print("\(f.lastPathComponent): step \(i + 1) (\(s.action)) needs \(p.label.lowercased()).")
                        problems += 1
                    }
                } else {
                    print("\(f.lastPathComponent): step \(i + 1) uses \(s.action), which isn't a known action.")
                    problems += 1
                }
            }
        } catch {
            print("\(f.lastPathComponent): \(error)")
            problems += 1
        }
    }
    print(problems == 0 ? "\(files.count) files, no problems." : "\(files.count) files, \(problems) problem\(problems == 1 ? "" : "s").")
    exit(problems == 0 ? 0 : 1)

case "log":
    let limit = option("--limit").flatMap(Int.init) ?? 20
    let f = DateFormatter(); f.dateFormat = "MMM d HH:mm:ss"
    for r in workspace.runLog.recent(limit: limit) {
        print("\(f.string(from: r.startedAt))  \(r.status.rawValue.padding(toLength: 16, withPad: " ", startingAt: 0)) \(r.commandName)  \(r.headline)\(r.trigger.map { "  via \($0)" } ?? "")")
        if let fl = r.failure { print("    \(fl.message)") }
    }

case "check-shortcuts":
    let files = args.filter { !$0.hasPrefix("--") }
    guard let report = files.first else { fail("Give a menus probe's report, such as probes/logic-menus.json. Make one with: sonicflow-cli probe logic-menus") }
    guard let data = try? Data(contentsOf: URL(fileURLWithPath: report)), let json = try? JSONValue.decode(data).objectValue,
          let app = json["app"]?.stringValue else { fail("\(report) isn't a probe report.") }
    guard let menus = json["captures"]?.objectValue?["shortcuts"].flatMap(MenuShortcut.list) else {
        fail("\(report) holds no shortcuts. Run the probe again with the app open.")
    }
    var toCheck = library.sortedCommands
    if let folder = files.dropFirst().first {
        let dir = URL(fileURLWithPath: folder).appendingPathComponent("commands")
        toCheck = ((try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []).compactMap { try? CommandFile.load($0) }
        if toCheck.isEmpty { fail("No commands found in \(dir.path).") }
    }
    print(MenuShortcuts.markdown(toCheck, app: app, menus: menus), terminator: "")

case "compatibility":
    let dir = URL(fileURLWithPath: args.first { !$0.hasPrefix("--") } ?? "Packs")
    let info = Compatibility.load(packsIn: dir)
    if info.isEmpty { fail("No packs found in \(dir.path).") }
    print(Compatibility.markdown(info), terminator: "")

case "to-script":
    guard let id = args.first, let c = workspace.library.command(id) else { fail("Give the ID of a command in your library.") }
    guard case .macro = c.kind else { fail("\(c.name) is already a script.") }
    print(MacroToScript.convert(c), terminator: "")

case "report":
    let recent = workspace.runLog.recent(limit: 500)
    let wanted = args.first { !$0.hasPrefix("--") }
    guard let run = wanted.map({ id in recent.first { $0.id == id || $0.id.hasPrefix(id) } }) ?? recent.first(where: { $0.status == .failed }) else {
        fail(wanted == nil ? "No failed runs in the log." : "No run with ID \(wanted!) in the log.")
    }
    #if os(macOS)
    let v = ProcessInfo.processInfo.operatingSystemVersion
    let macOS: String? = "\(v.majorVersion).\(v.minorVersion).\(v.patchVersion)"
    #else
    let macOS: String? = nil
    #endif
    print(RunReport.markdown(run, appVersion: run.app.flatMap { TerminalHost().appVersion($0) }, macOS: macOS,
                             command: workspace.library.command(run.commandID), includeCommand: args.contains("--with-command")), terminator: "")

case "serve":
    let port = UInt16(option("--port") ?? "8443") ?? 8443
    let bind = option("--bind") ?? "0.0.0.0"
    let pair = flag("--pair")
    if let room = option("--room") { workspace.roomName = room; terminalHost.roomName = room }
    // Phones show this app's decks as tabs and the rest under More decks, as the Mac app does with the app in front.
    if let app = option("--app") { workspace.workingApp = AppNames.bundleID(forName: app) ?? app }
    let allowAny = flag("--allow-any-network")
    let secure = flag("--secure")
    guard let web = option("--web-root").map({ URL(fileURLWithPath: $0) }) ?? Workspace.findSurfaceWebRoot() else {
        fail("Can't find the surface web app. Build it with `npm run build` in Surfaces, or pass --web-root.")
    }
    do {
        #if os(macOS)
        if secure {
            // HTTPS as the Mac app serves it, which the iPhone and iPad app needs.
            let bound = try workspace.startSecureSurfaceServer(port: port, webRoot: web)
            print("Serving surfaces on https://\(MachineName.network):\(bound) from \(web.path)")
            if pair {
                let code = workspace.pairing.startPairing()
                print("Pairing code: \(code)  (open https://\(MachineName.network):\(bound)/#pair=\(code)\(workspace.certificateFingerprint.map { "&cert=\($0)" } ?? ""))")
            }
            workspace.events.start()
            signal(SIGINT) { _ in exit(0) }
            while true { workspace.server?.broadcastSnapshot(); if !RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(2)) { sleep(2) } }
        }
        #else
        if secure { fail("--secure needs a Mac.") }
        #endif
        let bound = try workspace.startSurfaceServer(port: port, webRoot: web, bindAddress: bind, allowNonLocal: allowAny)
        print("Serving surfaces on http://\(bind == "0.0.0.0" ? library.macName : bind):\(bound) from \(web.path)")
        print("Note: the CLI serves plain HTTP for testing. The Mac app serves HTTPS, and so does --secure on a Mac.")
        if let oscPort = option("--osc-port").flatMap(UInt16.init) {
            let p = try workspace.startOSC(port: oscPort)
            print("Listening for OSC on UDP \(p). Send /\(AppInfo.folderName.lowercased())/run <commandID> to run a command.")
        }
        for problem in workspace.startOSCFeedback() { print("Note: \(problem)") }
        if !workspace.oscFeedbackPorts.isEmpty {
            print("Listening for OSC feedback from packs on UDP \(workspace.oscFeedbackPorts.map(String.init).joined(separator: ", ")) (this Mac only).")
        }
        if pair {
            let code = workspace.pairing.startPairing()
            print("Pairing code: \(code)  (open http://<this-mac>:\(bound)/#pair=\(code))")
        }
        workspace.events.start()
        // Reload when files change, so edits show on surfaces.
        let watcher = DispatchSource.makeTimerSource()
        watcher.schedule(deadline: .now() + 2, repeating: 2)
        watcher.setEventHandler { workspace.server?.broadcastSnapshot() }
        watcher.resume()
        signal(SIGINT) { _ in exit(0) }
        #if os(macOS)
        // Keeps the list of open apps current, which dispatchMain() doesn't.
        while true { if !RunLoop.main.run(mode: .default, before: .distantFuture) { sleep(1) } }
        #else
        dispatchMain()
        #endif
    } catch {
        fail("Can't start the server: \(error)")
    }

case "ptsl":
    // Send one command to Pro Tools' scripting interface and print the answer.
    let port = option("--port").flatMap(Int.init) ?? PTSL.port
    guard let command = args.first else {
        print("Usage: sonicflow-cli ptsl <Command> [JSON body] [--port 31416]\nCommands:")
        for c in PTSL.commands { print("  \(c.name.padding(toLength: 30, withPad: " ", startingAt: 0)) \(c.id)  \(c.since)  \(c.summary)") }
        exit(0)
    }
    var body: JSONValue? = nil
    if args.count > 1 {
        guard let b = try? JSONValue.decode(args[1]) else { fail("The body isn't valid JSON: \(args[1])") }
        body = b
    }
    do {
        let answer = try PTSLClient(port: port).send(command, body: body)
        print((try? JSONValue.encodeString(answer)) ?? "{}")
    } catch {
        fail(error.localizedDescription)
    }
case "osc-check":
    let app = args.first
    let ws = workspace
    let checks = blocking { await ws.checkOSCFeedback(app: app) }
    if checks.isEmpty { print("No installed pack checks an app over OSC\(app.map { " for \($0)" } ?? "").") }
    for c in checks { print("\(c.answering ? "ok  " : "FAIL") \(c.pack): \(c.message)") }
    // Live not answering: say whether AbletonOSC is where Live looks for it.
    if checks.contains(where: { !$0.answering && $0.pack.contains("Ableton") }) {
        print("     \(AbletonOSCSetup.message(AbletonOSCSetup.state(home: FileManager.default.homeDirectoryForCurrentUser)))")
    }
    if checks.contains(where: { !$0.answering }) { exit(1) }

case "themes":
    for t in workspace.themes.themes {
        let warnings = Contrast.check(t)
        print("\(t.id)  \(t.name)  \(t.design.title)\(warnings.isEmpty ? "" : "  \(warnings.count) contrast warnings")")
        for w in warnings { print("    \(w.message)") }
    }

case "pack-diff":
    guard let file = args.first else { fail("Name a pack file or folder.") }
    let p: PackIO.Preview = blocking { try await PackIO.preview(URL(fileURLWithPath: file), library: library) }
    guard let d = p.diff else { print("\(p.manifest.name) isn't installed, so everything in it is new: \(count(p.commands.count, "command")), \(count(p.decks.count, "deck"))."); exit(0) }
    print(p.manifest.name)
    d.lines.forEach { print($0) }

case "pack-import":
    guard let file = args.first else { fail("Name a pack file.") }
    let sem = DispatchSemaphore(value: 0)
    final class PBox: @unchecked Sendable { var preview: PackIO.Preview?; var error: Error? }
    let box = PBox()
    Task {
        do { box.preview = try await PackIO.preview(URL(fileURLWithPath: file), library: library) } catch { box.error = error }
        sem.signal()
    }
    waitRunningMainLoop(sem)
    if let e = box.error { fail("\(e)") }
    let p = box.preview!
    print("\(p.manifest.name) \(p.manifest.version): \(count(p.commands.count, "command")), \(count(p.decks.count, "deck"))" + (p.surfaces.isEmpty ? "" : ", \(count(p.surfaces.count, "surface"))"))
    if !p.permissions.isEmpty { print("Uses: \(p.permissions.sorted().joined(separator: ", ")). Those commands ask for review before their first run.") }
    for w in p.warnings { print("Warning: \(w)") }
    if let d = p.diff { d.lines.forEach { print($0) } } else if !p.updates.isEmpty { print("Updates \(p.updates.count) installed commands.") }
    do { try PackIO.install(p, into: library) } catch { fail("Couldn't install: \(error)") }
    print("Installed.")

case "pack-export":
    guard let file = args.first else { fail("Name the file to write.") }
    args.removeFirst()
    guard let id = option("--id") else { fail("Give the pack an ID with --id.") }
    let name = option("--name") ?? id
    var decks: [String] = [], commands: [String] = [], surfaces: [String] = []
    while let d = option("--deck") { decks.append(d) }
    while let s = option("--surface") { surfaces.append(s) }
    while let c = option("--command") { commands.append(c) }
    let sem = DispatchSemaphore(value: 0)
    final class EBox: @unchecked Sendable { var error: Error? }
    let box = EBox()
    Task {
        do { try await PackIO.export(manifest: PackManifest(id: id, name: name, author: library.author), commandIDs: commands, deckIDs: decks,
                                     surfaceIDs: surfaces, from: library, to: URL(fileURLWithPath: file)) } catch { box.error = error }
        sem.signal()
    }
    waitRunningMainLoop(sem)
    if let e = box.error { fail("Couldn't export: \(e)") }
    print("Wrote \(file)")

case "import-applescript":
    guard let file = args.first else { fail("Name an AppleScript file (.applescript or text).") }
    args.removeFirst()
    guard let text = try? String(contentsOfFile: file, encoding: .utf8) else { fail("Can't read \(file). Save compiled .scpt files as text first.") }
    let name = option("--name") ?? URL(fileURLWithPath: file).deletingPathExtension().lastPathComponent
    let result = AppleScriptImport.convert(text, name: name)
    do { _ = try library.save(result.command) } catch { fail("Couldn't save: \(error)") }
    print("Made \(name) (\(result.command.id)): \(result.converted) steps converted, \(result.kept) kept as AppleScript.")
    for n in result.notes { print("  \(n)") }

case "make-deck":
    let rows = option("--rows").flatMap(Int.init) ?? 3, columns = option("--columns").flatMap(Int.init) ?? 5
    let tag = option("--tag")
    let name = option("--name")
    let commands: [Command]
    if let tag {
        commands = library.commands.values.map(\.value).filter { $0.tags.contains { $0.caseInsensitiveCompare(tag) == .orderedSame } }
            .sorted { $0.name.lowercased() < $1.name.lowercased() }
    } else {
        commands = args.compactMap { library.command($0) }
        let missing = args.filter { library.command($0) == nil }
        if !missing.isEmpty { fail("No command called \(missing.joined(separator: ", ")).") }
    }
    guard !commands.isEmpty else { fail(tag.map { "No command is tagged \($0)." } ?? "Name a tag with --tag, or command IDs.") }
    let taken = Set(library.decks.keys)
    let id = DeckGenerator.id(forTag: tag ?? name ?? "selection", taken: taken)
    let decks = DeckGenerator.decks(id: id, name: name ?? tag.map(DeckGenerator.name(forTag:)) ?? "My commands",
                                    entries: DeckGenerator.entries(commands), rows: rows, columns: columns, app: DeckGenerator.sharedApp(commands))
    do { for d in decks { _ = try library.save(d) } } catch { fail("Couldn't save: \(error)") }
    print("Made \(decks[0].name) (\(id)): \(commands.count) commands on \(decks.count) deck\(decks.count == 1 ? "" : "s") of \(rows) × \(columns).")

case "pack-index":
    guard let outDir = option("--out").map({ URL(fileURLWithPath: ($0 as NSString).expandingTildeInPath, isDirectory: true) }) else {
        fail("Say where to write the index with --out DIR.")
    }
    let indexName = option("--name")
    guard !args.isEmpty else { fail("Name the pack folders or pack files to list.") }
    let sources = args.map { URL(fileURLWithPath: ($0 as NSString).expandingTildeInPath) }
    let index: PackIndex = blocking { try await PackIndexClient.build(packs: sources, outDir: outDir, name: indexName, library: library) }
    for p in index.problems() { print("Problem: \(p)") }
    do {
        try JSONEncoder.pretty.encode(index).write(to: outDir.appendingPathComponent("index.json"))
    } catch { fail("Couldn't write the index: \(error)") }
    for e in index.packs { print("\(e.id) \(e.version)  \(count(e.commands, "command")), \(count(e.decks, "deck"))  \(e.url)") }
    print("Wrote \(outDir.appendingPathComponent("index.json").path). Publish the folder as it is; pack urls are relative to the index.")

case "packs", "pack-get":
    guard let raw = option("--index") ?? ProcessInfo.processInfo.environment["SONICFLOW_PACK_INDEX"] else {
        fail("Give the pack index address with --index URL, or set SONICFLOW_PACK_INDEX.")
    }
    let indexURL = raw.contains("://") ? URL(string: raw)! : URL(fileURLWithPath: (raw as NSString).expandingTildeInPath)
    let index: PackIndex = blocking { try await PackIndexClient.fetch(indexURL) }
    let installed = library.packs.mapValues(\.manifest.version)
    if verb == "packs" {
        let hits = index.search(args.joined(separator: " "))
        if hits.isEmpty { print("No packs match.") }
        for e in hits {
            let state: String
            switch PackIndex.status(of: e, installed: installed) {
            case .notInstalled: state = ""
            case .installed: state = "  (installed)"
            case .update(let from): state = "  (update from \(from))"
            }
            print("\(e.id)  \(e.name) \(e.version)\(e.author.map { " by \($0)" } ?? "")\(state)")
            if let d = e.description { print("    \(d)") }
            if !e.permissions.isEmpty { print("    Uses: \(e.permissions.joined(separator: ", "))") }
        }
    } else {
        guard let id = args.first, let entry = index.packs.first(where: { $0.id == id }) else { fail("The index has no pack with that ID. List them with `packs`.") }
        let file: URL = blocking { try await PackIndexClient.download(entry, indexURL: indexURL) }
        let p: PackIO.Preview = blocking { try await PackIO.preview(file, library: library) }
        print("\(p.manifest.name) \(p.manifest.version): \(count(p.commands.count, "command")), \(count(p.decks.count, "deck")). The download matches the index.")
        if !p.permissions.isEmpty { print("Uses: \(p.permissions.sorted().joined(separator: ", ")). Those commands ask for review before their first run.") }
        for w in p.warnings { print("Warning: \(w)") }
        p.diff?.lines.forEach { print($0) }
        do { try PackIO.install(p, into: library) } catch { fail("Couldn't install: \(error)") }
        print("Installed.")
    }

case "import-soundflow":
    guard let file = args.first else { fail("Name a SoundFlow script file (.js or text).") }
    args.removeFirst()
    guard let text = try? String(contentsOfFile: file, encoding: .utf8) else { fail("Can't read \(file).") }
    let name = option("--name") ?? URL(fileURLWithPath: file).deletingPathExtension().lastPathComponent
    let result = SoundFlowScript.importScript(text, name: name)
    do { _ = try library.save(result.command) } catch { fail("Couldn't save: \(error)") }
    print("Made \(name) (\(result.command.id))" + (result.command.app.map { " for \($0)" } ?? "") + ".")
    if result.notes.isEmpty { print("Every call it uses is supported.") }
    else { print("\(result.notes.count) call\(result.notes.count == 1 ? "" : "s") won't run yet:"); for n in result.notes { print("  \(n)") } }

default:
    print(usage)
    exit(1)
}

/// "1 deck", "2 decks".
/// A command by ID from the commands folder beside a deck or surface file's folder (its pack or library layer), else
/// from the library. A preset's suffix is dropped.
func commandNamed(_ id: String, near file: URL) -> Command? {
    let base = String(id.split(separator: "#").first ?? "")
    guard !base.isEmpty else { return nil }
    let dir = file.deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("commands")
    for f in (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? [] {
        if let c = try? CommandFile.load(f), c.id == base { return c }
    }
    return library.command(base)
}

func count(_ n: Int, _ word: String) -> String { "\(n) \(word)\(n == 1 ? "" : "s")" }

final class ResultBox: @unchecked Sendable { var record: RunRecord? }

/// Runs async work from the top-level CLI code and fails with its message.
final class BlockingBox<T>: @unchecked Sendable { var result: Result<T, Error>? }
func blocking<T>(_ work: @escaping @Sendable () async throws -> T) -> T {
    let box = BlockingBox<T>()
    let sem = DispatchSemaphore(value: 0)
    Task { do { box.result = .success(try await work()) } catch { box.result = .failure(error) }; sem.signal() }
    waitRunningMainLoop(sem)
    switch box.result! {
    case .success(let v): return v
    case .failure(let e): fail("\(e)")
    }
}

import Foundation
import Engine
import Core
import Server
import Themes
import Triggers

// patchbay-cli: run, check and serve commands from a terminal. Useful for CI, for packs and for headless rooms.

let usage = """
Usage: patchbay-cli <command> [options]

Commands:
  list                       List commands and decks in the library
  run <id|file> [--dry-run] [--input key=value ...]
                             Run a command by ID or from a .json/.js file
  lint [paths ...]           Check command files for errors (defaults to the library)
  log [--limit N]            Show recent runs
  serve [--port N] [--pair]  Serve phone and tablet surfaces. --pair prints a pairing code.
  themes                     List themes and contrast warnings

Options:
  --library <path>           Library folder (default: \(Library.defaultRoot.path))
"""

final class TerminalHost: AutomationHost, @unchecked Sendable {
    func machineVariables() -> [String: JSONValue] {
        ["room": .string(ProcessInfo.processInfo.environment["PATCHBAY_ROOM"] ?? ProcessInfo.processInfo.hostName)]
    }
    func prompt(_ input: CommandInput, commandName: String) async throws -> JSONValue {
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
func fail(_ message: String) -> Never {
    FileHandle.standardError.write((message + "\n").data(using: .utf8)!)
    exit(1)
}

let root = option("--library").map { URL(fileURLWithPath: ($0 as NSString).expandingTildeInPath) } ?? Library.defaultRoot
guard let verb = args.first else { print(usage); exit(0) }
args.removeFirst()

let workspace: Workspace
do { workspace = try Workspace(root: root, host: TerminalHost()) } catch { fail("Can't open the library at \(root.path): \(error)") }
let library = workspace.library

switch verb {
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
        let parts = kv.split(separator: "=", maxSplits: 1).map(String.init)
        if parts.count == 2 { inputs[parts[0]] = Double(parts[1]).map(JSONValue.number) ?? .string(parts[1]) }
    }
    let command: Command
    if FileManager.default.fileExists(atPath: target) {
        do { command = try CommandFile.load(URL(fileURLWithPath: target)) } catch { fail("\(target): \(error)") }
    } else if let c = library.command(target) {
        command = c
    } else if let hit = library.search(target).first(where: { $0.kind == .command }), let c = library.command(hit.id) {
        command = c
    } else {
        fail("No command matches \(target).")
    }
    workspace.engine.onEvent = { event in
        switch event {
        case .stepFinished(_, let s):
            let mark = ["passed": "ok  ", "failed": "FAIL", "skipped": "skip", "dry": "dry "][s.status.rawValue] ?? "    "
            print("\(mark) \(s.index). \(s.summary)\(s.attempts > 1 ? " (\(s.attempts) tries)" : "")  \(s.durationMs)ms")
            if let m = s.message, s.status == .failed { print("     \(m)") }
            if let sg = s.suggestion, s.status == .failed { print("     \(sg)") }
        default: break
        }
    }
    let sem = DispatchSemaphore(value: 0)
    let box = ResultBox()
    let reviewed = flag("--reviewed")
    Task {
        box.record = await workspace.engine.run(command, options: RunOptions(dryRun: dry, inputs: inputs, trigger: "CLI", reviewed: reviewed))
        sem.signal()
    }
    sem.wait()
    let r = box.record!
    for m in r.messages { print("log  \(m)") }
    print("\(r.commandName): \(r.status.rawValue). \(r.headline). \(r.durationMs)ms")
    if let f = r.failure { print(f.message); print(f.suggestion) }
    exit(r.status == .passed || r.status == .passedWithErrors ? 0 : 2)

case "lint":
    var urls: [URL] = args.map { URL(fileURLWithPath: $0) }
    if urls.isEmpty { urls = [library.personalURL.appendingPathComponent("commands")] }
    var files: [URL] = []
    for u in urls {
        var isDir: ObjCBool = false
        if FileManager.default.fileExists(atPath: u.path, isDirectory: &isDir), isDir.boolValue {
            let e = FileManager.default.enumerator(at: u, includingPropertiesForKeys: nil)
            while let f = e?.nextObject() as? URL {
                if ["json", "js"].contains(f.pathExtension), f.lastPathComponent != "pack.json" { files.append(f) }
            }
        } else { files.append(u) }
    }
    var problems = 0
    for f in files {
        do {
            let c = try CommandFile.load(f)
            for (i, s) in c.allSteps.enumerated() {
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
    print(problems == 0 ? "\(files.count) files, no problems." : "\(files.count) files, \(problems) problems.")
    exit(problems == 0 ? 0 : 1)

case "log":
    let limit = option("--limit").flatMap(Int.init) ?? 20
    let f = DateFormatter(); f.dateFormat = "MMM d HH:mm:ss"
    for r in workspace.runLog.recent(limit: limit) {
        print("\(f.string(from: r.startedAt))  \(r.status.rawValue.padding(toLength: 16, withPad: " ", startingAt: 0)) \(r.commandName)  \(r.headline)\(r.trigger.map { "  via \($0)" } ?? "")")
        if let fl = r.failure { print("    \(fl.message)") }
    }

case "serve":
    let port = UInt16(option("--port") ?? "8443") ?? 8443
    let bind = option("--bind") ?? "0.0.0.0"
    let pair = flag("--pair")
    if let room = option("--room") { workspace.roomName = room }
    let allowAny = flag("--allow-any-network")
    guard let web = option("--web-root").map({ URL(fileURLWithPath: $0) }) ?? Workspace.findSurfaceWebRoot() else {
        fail("Can't find the surface web app. Build it with `npm run build` in Surfaces, or pass --web-root.")
    }
    do {
        let bound = try workspace.startSurfaceServer(port: port, webRoot: web, bindAddress: bind, allowNonLocal: allowAny)
        print("Serving surfaces on http://\(bind == "0.0.0.0" ? library.macName : bind):\(bound) from \(web.path)")
        print("Note: the CLI serves plain HTTP for testing. The Mac app serves HTTPS.")
        if pair {
            let code = workspace.pairing.startPairing()
            print("Pairing code: \(code)  (open http://<this-mac>:\(bound)/#pair=\(code))")
        }
        // Reload when files change, so edits show on surfaces.
        let watcher = DispatchSource.makeTimerSource()
        watcher.schedule(deadline: .now() + 2, repeating: 2)
        watcher.setEventHandler { workspace.server?.broadcastSnapshot() }
        watcher.resume()
        signal(SIGINT) { _ in exit(0) }
        dispatchMain()
    } catch {
        fail("Can't start the server: \(error)")
    }

case "themes":
    for t in workspace.themes.themes {
        let warnings = Contrast.check(t)
        print("\(t.id)  \(t.name)  \(t.design.title)\(warnings.isEmpty ? "" : "  \(warnings.count) contrast warnings")")
        for w in warnings { print("    \(w.message)") }
    }

default:
    print(usage)
    exit(1)
}

final class ResultBox: @unchecked Sendable { var record: RunRecord? }

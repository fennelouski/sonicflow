import Foundation
import Engine
#if canImport(Glibc)
import Glibc
#elseif canImport(Darwin)
import Darwin
#endif

/// Actions that work on any platform: files, shell, waits, input, variables, logging and OSC.
/// macOS-only actions (UI, menus, keys, mouse, windows, AppleScript, MIDI) register from MacActions.
public enum PortableActions {
    public static func register(_ r: ActionRegistry) {
        // Wait
        r.register("wait.time") { step, ctx in
            let ms = step["ms"]?.intValue ?? 0
            if !ctx.dryRun { try await Task.sleep(nanoseconds: UInt64(max(0, ms)) * 1_000_000) }
            return .null
        }
        r.register("wait.condition") { step, ctx in
            guard let cond = step["condition"] else { throw AutomationError.invalidStep("Add a condition to wait for.") }
            let ok = try await ctx.poll(intervalMs: 100) { try await ctx.engine.evaluate(cond, ctx: ctx) ? true : nil }
            if ok == nil { throw AutomationError.conditionNotMet(timeoutMs: ctx.timeoutMs) }
            return true
        }

        // Input
        r.register("input.prompt") { step, ctx in
            let key = step["saveAs"]?.stringValue ?? "value"
            let input = CommandInput(key: key, type: .text, prompt: step["prompt"]?.stringValue ?? key, defaultValue: step["default"])
            return try await ctx.host.prompt(input, commandName: ctx.command.name)
        }
        r.register("input.choose") { step, ctx in
            let key = step["saveAs"]?.stringValue ?? "choice"
            // From a list in live state, such as protools.markers: the choices are its items' titles, as a list deck
            // shows them, and the answer is the chosen item, so {{choice.number}} or {{choice.itemTitle}} reach it.
            var items: [DeckList.Item] = []
            if let stateKey = step["fromState"]?.stringValue?.trimmingCharacters(in: .whitespaces), !stateKey.isEmpty {
                items = DeckList(stateKey: stateKey, commandID: "").items(in: ctx.engine.state)
                if items.isEmpty { throw AutomationError.invalidStep("\(stateKey) has nothing to choose from yet. Run the command that fills it first.") }
            }
            let options = !items.isEmpty ? items.map(\.title) : step["options"]?.arrayValue?.compactMap(\.stringValue)
                ?? step["options"]?.stringValue?.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) } ?? []
            if options.isEmpty { throw AutomationError.invalidStep("Give the options, or a state list to choose from.") }
            let question = step["prompt"]?.stringValue ?? key
            let answer: JSONValue
            if step["onStreamDeck"]?.boolValue == true,
               let picked = try await ctx.host.chooseOnHardware(prompt: question, options: options, device: step["device"]?.stringValue) {
                answer = .string(picked)
            } else {
                let input = CommandInput(key: key, type: .choice, prompt: question, defaultValue: step["default"], options: options)
                answer = try await ctx.host.prompt(input, commandName: ctx.command.name)
            }
            if let title = answer.stringValue, let item = items.first(where: { $0.title == title }) { return .object(item.inputs) }
            return answer
        }
        r.register("input.confirm") { step, ctx in
            let input = CommandInput(key: "confirm", type: .bool, prompt: step["prompt"]?.stringValue ?? "Continue?", defaultValue: true)
            let answer = try await ctx.host.prompt(input, commandName: ctx.command.name)
            if answer.boolValue != true { throw AutomationError.cancelledByUser }
            return true
        }

        // Variables and logging
        r.register("system.setVariable") { step, ctx in
            guard let name = step["name"]?.stringValue, !name.isEmpty else { throw AutomationError.invalidStep("Name the variable.") }
            let v = step["value"] ?? .null
            ctx.set(name, v)
            return v
        }
        r.register("system.calculate") { step, ctx in
            guard let text = step["expression"]?.stringValue, !text.trimmingCharacters(in: .whitespaces).isEmpty else {
                throw AutomationError.invalidStep("Write what to calculate, such as tempo + 1.")
            }
            let vars = ctx.variables
            do {
                let v = try Calculation.evaluate(text) { Calculation.number(Template.lookup($0, vars)) }
                if let digits = step["digits"]?.intValue, digits > 0 { return .string(Calculation.padded(v, digits: digits)) }
                return .number(v)
            } catch let e as Calculation.Failure {
                throw AutomationError.invalidStep(e.description)
            }
        }
        r.register("text.nextNumber") { step, _ in
            guard let text = step["text"]?.stringValue, !text.trimmingCharacters(in: .whitespaces).isEmpty else {
                throw AutomationError.invalidStep("Give the name to number, such as {{name}}.")
            }
            return .string(Calculation.nextNumber(text, start: step["start"]?.intValue ?? 2))
        }
        r.register("state.set") { step, ctx in
            guard let key = step["key"]?.stringValue, !key.isEmpty else { throw AutomationError.invalidStep("Name the state key.") }
            let v = step["value"] ?? .bool(true)
            ctx.engine.setState(key, v)
            return v
        }
        r.register("state.get") { step, ctx in
            guard let key = step["key"]?.stringValue, !key.isEmpty else { throw AutomationError.invalidStep("Name the state key.") }
            return ctx.engine.state[key] ?? step["default"] ?? .bool(false)
        }
        r.register("system.log") { step, ctx in
            ctx.log(step["message"]?.stringValue ?? "")
            return .null
        }

        // Files
        r.register("files.exists") { step, _ in
            .bool(FileManager.default.fileExists(atPath: try path(step, "path")))
        }
        r.register("files.list") { step, _ in
            let dir = try path(step, "path")
            let pattern = step["pattern"]?.stringValue ?? "*"
            var names = try FileManager.default.contentsOfDirectory(atPath: dir)
            if step["recursive"]?.boolValue == true {
                // Files only, by their path under the folder. Hidden files and what's inside them stay out.
                names = (FileManager.default.enumerator(atPath: dir)?.compactMap { $0 as? String } ?? []).filter { sub in
                    var isDir: ObjCBool = false
                    return !sub.split(separator: "/").contains { $0.hasPrefix(".") }
                        && FileManager.default.fileExists(atPath: (dir as NSString).appendingPathComponent(sub), isDirectory: &isDir) && !isDir.boolValue
                }
            }
            names = names.filter { Wildcard.matches(pattern, ($0 as NSString).lastPathComponent) }.sorted()
            return .array(names.map { .string((dir as NSString).appendingPathComponent($0)) })
        }
        r.register("files.createFolder") { step, _ in
            let p = try path(step, "path")
            try FileManager.default.createDirectory(atPath: p, withIntermediateDirectories: true)
            return .string(p)
        }
        r.register("files.readText") { step, _ in
            let p = try path(step, "path")
            try ensureExists(p)
            let size = (try FileManager.default.attributesOfItem(atPath: p)[.size] as? NSNumber)?.intValue ?? 0
            guard size <= 20_000_000 else { throw AutomationError.actionFailed("\((p as NSString).lastPathComponent) is too big to read as text: the limit is 20 MB.") }
            let data = try Data(contentsOf: URL(fileURLWithPath: p))
            // UTF-8, or Latin-1 for older exports such as Pro Tools' session text.
            guard let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) else {
                throw AutomationError.actionFailed("\((p as NSString).lastPathComponent) isn't a text file.")
            }
            return .string(text)
        }
        r.register("files.writeText") { step, _ in
            let p = try path(step, "path")
            guard let text = step["text"]?.stringValue else { throw AutomationError.invalidStep("Add the text to write.") }
            let folder = (p as NSString).deletingLastPathComponent
            if !folder.isEmpty { try ensureExists(folder) }
            if step["append"]?.boolValue == true, let file = FileHandle(forWritingAtPath: p) {
                defer { try? file.close() }
                try file.seekToEnd()
                try file.write(contentsOf: Data(text.utf8))
            } else {
                try Data(text.utf8).write(to: URL(fileURLWithPath: p), options: .atomic)
            }
            return .string(p)
        }
        r.register("files.move") { step, _ in
            let (src, dst) = try (path(step, "path"), path(step, "to"))
            try ensureExists(src)
            let dest = destination(src, dst)
            try FileManager.default.moveItem(atPath: src, toPath: dest)
            return .string(dest)
        }
        #if os(macOS)
        r.register("files.trash") { step, _ in
            let src = try path(step, "path")
            try ensureExists(src)
            var put: NSURL?
            try FileManager.default.trashItem(at: URL(fileURLWithPath: src), resultingItemURL: &put)
            return .string(put?.path ?? "")
        }
        #endif
        r.register("files.copy") { step, _ in
            let (src, dst) = try (path(step, "path"), path(step, "to"))
            try ensureExists(src)
            let dest = destination(src, dst)
            try FileManager.default.copyItem(atPath: src, toPath: dest)
            return .string(dest)
        }
        r.register("files.rename") { step, _ in
            let src = try path(step, "path")
            guard let name = step["to"]?.stringValue, !name.isEmpty, !name.contains("/") else {
                throw AutomationError.invalidStep("Give a new file name without a folder.")
            }
            try ensureExists(src)
            let dest = ((src as NSString).deletingLastPathComponent as NSString).appendingPathComponent(name)
            try FileManager.default.moveItem(atPath: src, toPath: dest)
            return .string(dest)
        }
        r.register("files.zip") { step, ctx in
            let src = try path(step, "path")
            try ensureExists(src)
            let dest = try step["to"].map { _ in try path(step, "to") } ?? src + ".zip"
            #if os(macOS)
            _ = try await Shell.run("/usr/bin/ditto", ["-c", "-k", "--sequesterRsrc", "--keepParent", src, dest], ctx: ctx)
            #else
            let parent = (src as NSString).deletingLastPathComponent
            _ = try await Shell.run("/usr/bin/env", ["zip", "-qr", dest, (src as NSString).lastPathComponent], cwd: parent, ctx: ctx)
            #endif
            return .string(dest)
        }

        // Shell
        r.register("system.shell") { step, ctx in
            guard let cmd = step["command"]?.stringValue, !cmd.isEmpty else { throw AutomationError.invalidStep("Add a shell command.") }
            #if os(macOS)
            let shell = "/bin/zsh"
            #else
            let shell = "/bin/sh"
            #endif
            let out = try await Shell.run(shell, ["-c", cmd], cwd: step["cwd"]?.stringValue.map(expand), ctx: ctx)
            return .string(out.trimmingCharacters(in: .whitespacesAndNewlines))
        }

        // OSC
        r.register("osc.send") { step, _ in
            guard let host = step["host"]?.stringValue, let port = step["port"]?.intValue, let address = step["address"]?.stringValue else {
                throw AutomationError.invalidStep("OSC needs a host, a port and an address.")
            }
            let msg = OSCMessage(address, OSCMessage.arguments(from: step["args"], types: step["types"]?.stringValue))
            try UDP.send(msg.encoded(), host: host, port: UInt16(port))
            return .null
        }

        // Pro Tools' scripting interface
        r.register("ptsl.send") { step, ctx in
            guard let command = step["command"]?.stringValue, !command.isEmpty else { throw AutomationError.invalidStep("Choose a Pro Tools SDK command, such as GetSessionName.") }
            var body = step["body"]
            if case .string(let s)? = body { body = s.isEmpty ? nil : try? JSONValue.decode(s) }
            let answer = try PTSLClient.shared.send(command, body: body, timeoutMs: step["timeoutMs"]?.intValue ?? 5_000)
            ctx.log("Pro Tools answered \(command)")
            return answer
        }
        r.register("ptsl.selectTracks") { step, _ in
            let names = PTSL.trackNames(step["tracks"])
            guard !names.isEmpty else { throw AutomationError.invalidStep("Name the tracks to select.") }
            _ = try PTSLClient.shared.send("SelectTracksByName", body: .object([
                "track_names": .array(names.map(JSONValue.string)), "selection_mode": .string(PTSL.selectionMode(step["mode"]?.stringValue)),
                "pagination_request": .object(["limit": .number(1000)]),
            ]))
            return .null
        }
        r.register("ptsl.trackState") { step, ctx in
            var names = PTSL.trackNames(step["tracks"])
            guard !names.isEmpty else { throw AutomationError.invalidStep("Name the tracks to change.") }
            guard let state = PTSL.trackState(step["state"]?.stringValue ?? "") else { throw AutomationError.invalidStep("Choose Mute, Solo, Record arm, Hidden or Inactive.") }
            var on = step["value"]?.stringValue?.lowercased() != "off"
            let toggles = step["value"]?.stringValue?.lowercased() == "toggle"
            var raw: [JSONValue] = []
            if toggles || step["tracks"]?.stringValue?.contains(",") == true {
                raw = try PTSLClient.shared.send("GetTrackList", body: PTSL.trackListBody).objectValue?["track_list"]?.arrayValue ?? []
                names = PTSL.trackNames(step["tracks"], in: raw.compactMap { $0.objectValue?["name"]?.stringValue })
            }
            if toggles {
                // Follow the first named track, as Pro Tools does when you click one of several selected tracks.
                guard let first = raw.first(where: { $0.objectValue?["name"]?.stringValue == names[0] }) else {
                    throw AutomationError.actionFailed("Pro Tools has no track called \(names[0]). Check the name, including capitals.")
                }
                on = !PTSL.isOn(first.objectValue?["track_attributes"]?.objectValue?[state.attribute])
            }
            _ = try PTSLClient.shared.send(state.command, body: .object(["track_names": .array(names.map(JSONValue.string)), "enabled": .bool(on)]))
            try await confirm(state, on: on, tracks: names, ctx: ctx)
            ctx.log("\(state.title) \(on ? "on" : "off"): \(names.joined(separator: ", "))")
            return .bool(on)
        }
        r.register("ptsl.tracks") { step, ctx in
            let answer = try PTSLClient.shared.send("GetTrackList", body: PTSL.trackListBody)
            let tracks = JSONValue.array(PTSL.filter(PTSL.tracks(answer), only: step["only"]?.stringValue))
            if (step["saveAs"]?.stringValue ?? "").isEmpty { ctx.set("tracks", tracks) } // the runner saves it under any other name
            return tracks
        }

        BounceQueueRunner.register(r)
        LogicBounceQueue.register(r)

        r.register("ptsl.nextSession") { step, _ in
            let label = try FinderLabel.number(step["skipLabel"])
            let info = PTSL.sessionInfo(["GetSessionPath": try PTSLClient.shared.send("GetSessionPath")])
            guard let path = info["path"]?.stringValue else { throw AutomationError.actionFailed("Pro Tools didn't say where the open session is.") }
            guard let next = try SessionQueue.next(after: path, skip: { url in try label.map { try FinderLabel.has($0, url) } ?? false }) else { return .null }
            return .object(["name": .string(BounceQueue.name(ofSession: next.file.path)), "file": .string(next.file.path), "folder": .string(next.folder.path)])
        }

        r.register("ptsl.session") { step, ctx in
            var answers: [String: JSONValue] = [:]
            for (i, command) in PTSL.sessionCommands.enumerated() {
                do { answers[command] = try PTSLClient.shared.send(command, body: nil) }
                catch where i > 0 { ctx.log("Pro Tools didn't answer \(command): \(error.localizedDescription)") }
            }
            let info = PTSL.sessionInfo(answers)
            if (step["saveAs"]?.stringValue ?? "").isEmpty { ctx.set("session", info) }
            ctx.log("Session: \(info["name"]?.stringValue ?? "") \(info["summary"]?.stringValue ?? "")")
            return info
        }

        r.register("deck.show") { step, ctx in
            guard let deck = step["deck"]?.stringValue, !deck.isEmpty else { throw AutomationError.invalidStep("Choose a deck to show.") }
            let done = try await ctx.host.showDeck(deck, on: step["device"]?.stringValue)
            ctx.log(done)
            return .null
        }

        // Headless hosts log notifications; the macOS app overrides this handler.
        r.register("system.notify") { step, ctx in
            ctx.log("Notification: \(step["message"]?.stringValue ?? "")")
            return .null
        }
    }

    /// Reads the track list back after a change, for up to a second in case Pro Tools shows it late. Fails when a track
    /// still shows the old state; when that can't be read, the log says so and the step goes on.
    static func confirm(_ state: PTSL.TrackState, on: Bool, tracks: [String], ctx: RunContext) async throws {
        let deadline = Date().addingTimeInterval(1)
        while true {
            let answer: JSONValue
            do { answer = try PTSLClient.shared.send("GetTrackList", body: PTSL.trackListBody, timeoutMs: 1_000) }
            catch { ctx.log("Couldn't check the change in Pro Tools: \(error.localizedDescription)"); return }
            switch PTSL.checkState(answer, tracks: tracks, state: state, on: on) {
            case .done: return
            case .unknown(let names):
                ctx.log("Couldn't check \(state.title) on \(names.joined(separator: ", ")): Pro Tools doesn't show it.")
                return
            case .unchanged(let names):
                guard Date() < deadline else {
                    throw AutomationError.actionFailed("Pro Tools accepted the change, but \(state.title) is still \(on ? "off" : "on") for \(names.joined(separator: ", ")). Look at the track in Pro Tools, then try again.")
                }
                try await Task.sleep(nanoseconds: 100_000_000)
            }
        }
    }

    static func expand(_ p: String) -> String { (p as NSString).expandingTildeInPath }

    static func path(_ step: Step, _ key: String) throws -> String {
        guard let p = step[key]?.stringValue, !p.isEmpty else { throw AutomationError.invalidStep("Choose a file for \(key).") }
        return expand(p)
    }

    static func ensureExists(_ p: String) throws {
        if !FileManager.default.fileExists(atPath: p) { throw AutomationError.fileNotFound(p) }
    }

    /// Moving into an existing folder keeps the file's name.
    static func destination(_ src: String, _ dst: String) -> String {
        var isDir: ObjCBool = false
        if FileManager.default.fileExists(atPath: dst, isDirectory: &isDir), isDir.boolValue {
            return (dst as NSString).appendingPathComponent((src as NSString).lastPathComponent)
        }
        return dst
    }
}

public enum Shell {
    /// Runs a process, returns stdout+stderr, throws `shellFailed` on a non-zero exit. Cancelling the task terminates it.
    @discardableResult
    public static func run(_ executable: String, _ args: [String], cwd: String? = nil, ctx: RunContext? = nil) async throws -> String {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: executable)
        p.arguments = args
        if let cwd { p.currentDirectoryURL = URL(fileURLWithPath: cwd) }
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = pipe
        let buffer = OutputBuffer()
        pipe.fileHandleForReading.readabilityHandler = { h in buffer.append { h.availableData } }
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (cont: CheckedContinuation<String, Error>) in
                p.terminationHandler = { proc in
                    pipe.fileHandleForReading.readabilityHandler = nil
                    buffer.append { (try? pipe.fileHandleForReading.readToEnd()) ?? Data() }
                    let out = buffer.string
                    if proc.terminationStatus == 0 { cont.resume(returning: out) }
                    else if proc.terminationReason == .uncaughtSignal { cont.resume(throwing: AutomationError.stoppedByPanic) }
                    else { cont.resume(throwing: AutomationError.shellFailed(code: proc.terminationStatus, output: out)) }
                }
                do { try p.run() } catch { cont.resume(throwing: AutomationError.actionFailed("Couldn't start \(executable): \(error.localizedDescription)")) }
            }
        } onCancel: {
            if p.isRunning { p.terminate() }
        }
    }

    final class OutputBuffer: @unchecked Sendable {
        private var data = Data()
        private let lock = NSLock()
        /// Reads inside the lock: otherwise the process can end, and the output be handed over, while the last piece has
        /// been taken from the pipe but not yet added.
        func append(_ read: () -> Data) { lock.lock(); data.append(read()); lock.unlock() }
        var string: String { lock.lock(); defer { lock.unlock() }; return String(decoding: data, as: UTF8.self) }
    }
}

public enum UDP {
    /// Sends one datagram. Resolves IPv4 hostnames.
    public static func send(_ data: Data, host: String, port: UInt16) throws {
        var hints = addrinfo()
        hints.ai_family = AF_INET
        #if canImport(Glibc)
        hints.ai_socktype = Int32(SOCK_DGRAM.rawValue)
        #else
        hints.ai_socktype = SOCK_DGRAM
        #endif
        var res: UnsafeMutablePointer<addrinfo>?
        guard getaddrinfo(host, String(port), &hints, &res) == 0, let info = res else {
            throw AutomationError.actionFailed("Couldn't find the host \(host).")
        }
        defer { freeaddrinfo(res) }
        let fd = socket(info.pointee.ai_family, info.pointee.ai_socktype, 0)
        guard fd >= 0 else { throw AutomationError.actionFailed("Couldn't open a UDP socket.") }
        defer { close(fd) }
        let sent = data.withUnsafeBytes { buf in sendto(fd, buf.baseAddress, data.count, 0, info.pointee.ai_addr, info.pointee.ai_addrlen) }
        if sent < 0 { throw AutomationError.actionFailed("Couldn't send to \(host):\(port).") }
    }
}

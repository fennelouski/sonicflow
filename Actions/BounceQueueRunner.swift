import Foundation
import Engine

/// Prints a BounceQueue through Pro Tools' scripting interface: opens each session, checks that it's the right one,
/// bounces, looks for the file and closes the session without saving. A bounce that Pro Tools refuses is noted and the
/// queue goes on. When Pro Tools stops answering, or waits for a person, the queue stops: what it shows is unknown then.
struct BounceQueueRunner {
    /// Its own connection, because a client sends one command at a time and a bounce can take an hour.
    var client = PTSLClient(port: PTSLClient.shared.port)
    var openTimeoutMs = 300_000
    var bounceTimeoutMs = 4 * 3_600_000
    /// How long a session may take to show as open, and a file to appear, after Pro Tools says it's done.
    /// SONICFLOW_PTSL_SETTLE_MS shortens it for tests.
    var settleMs = ProcessInfo.processInfo.environment["SONICFLOW_PTSL_SETTLE_MS"].flatMap(Int.init) ?? 15_000
    var progress: @Sendable (String) -> Void = { _ in }
    var log: @Sendable (String) -> Void = { _ in }

    struct Result: Sendable {
        var outcomes: [BounceQueue.Outcome]
        /// Why the queue ended early.
        var stopped: String?
    }

    /// The open session's name, or nil with none open.
    static func openSession(_ client: PTSLClient) throws -> String? {
        do { return try client.send("GetSessionName")["session_name"]?.stringValue.flatMap { $0.isEmpty ? nil : $0 } }
        catch let f as PTSL.Failure where f.type == "PT_NoOpenedSession" { return nil }
    }

    func run(_ queue: BounceQueue, offline: Bool, closeOpen: Bool) async throws -> Result {
        #if os(macOS)
        let awake = ProcessInfo.processInfo.beginActivity(options: [.userInitiated, .idleSystemSleepDisabled], reason: "Bouncing in Pro Tools")
        defer { ProcessInfo.processInfo.endActivity(awake) }
        #endif
        let client = self.client
        if let open = try await Self.offThread({ try Self.openSession(client) }) {
            guard closeOpen else { throw AutomationError.actionFailed("\(open) is open in Pro Tools. Close it first.") }
            _ = try await send("CloseSession", ["save_on_close": true], openTimeoutMs)
            log("Saved and closed \(open)")
        }
        var outcomes = Array(repeating: BounceQueue.Outcome.notStarted, count: queue.items.count)
        progress(BounceQueue.progress(outcomes, total: outcomes.count))
        for session in queue.sessions {
            let indices = queue.items.indices.filter { queue.items[$0].session == session }
            try stopIfCancelled(outcomes)
            let name = BounceQueue.name(ofSession: session)
            do {
                let rate = try await open(session, name: name)
                for i in indices {
                    try stopIfCancelled(outcomes)
                    do {
                        try await bounce(queue, queue.items[i], sampleRate: rate, offline: offline)
                        outcomes[i] = .printed
                    } catch let f as PTSL.Failure { outcomes[i] = .failed(f.message) }
                    catch let m as Missing { outcomes[i] = .failed(m.message) }
                    catch {
                        if Self.isCancel(error) { throw error }
                        outcomes[i] = .failed(Self.words(error)); throw error
                    }
                    progress(BounceQueue.progress(outcomes, total: outcomes.count))
                }
            } catch let f as PTSL.Failure {
                // The session itself didn't open.
                for i in indices where outcomes[i] == .notStarted { outcomes[i] = .failed("\(name) didn't open. \(f.message)") }
                progress(BounceQueue.progress(outcomes, total: outcomes.count))
            } catch {
                if Self.isCancel(error) { throw error }
                progress(BounceQueue.progress(outcomes, total: outcomes.count))
                return Result(outcomes: outcomes, stopped: "Stopped at \(name). \(Self.words(error))")
            }
            do {
                if try await Self.offThread({ try Self.openSession(client) }) != nil { _ = try await send("CloseSession", ["save_on_close": false], openTimeoutMs) }
            } catch {
                return Result(outcomes: outcomes, stopped: "\(name) didn't close. \(Self.words(error))")
            }
        }
        return Result(outcomes: outcomes, stopped: nil)
    }

    /// The file wasn't there after Pro Tools said it was done.
    struct Missing: Error { var message: String }

    /// Opens a session and gives its sample rate, once Pro Tools names that session as the open one.
    func open(_ path: String, name: String) async throws -> Int {
        _ = try await send("OpenSession", ["session_path": .string(path)], openTimeoutMs)
        let deadline = Date().addingTimeInterval(Double(settleMs) / 1000)
        var shown: String?
        while true {
            do { shown = try await send("GetSessionName", [:], 5_000)["session_name"]?.stringValue }
            catch let f as PTSL.Failure where Date() < deadline { _ = f }
            if let s = shown, Self.same(s, name) { break }
            guard Date() < deadline else {
                throw AutomationError.actionFailed(shown.map { "Pro Tools shows \($0) instead of \(name)." } ?? "Pro Tools doesn't show \(name) as open.")
            }
            try await Task.sleep(nanoseconds: 200_000_000)
        }
        let info = PTSL.sessionInfo(["GetSessionSampleRate": try await send("GetSessionSampleRate", [:], 5_000)])
        guard let rate = info["sampleRate"]?.intValue else {
            throw PTSL.Failure(command: "GetSessionSampleRate", type: "", message: "Pro Tools didn't give its sample rate.")
        }
        return rate
    }

    func bounce(_ queue: BounceQueue, _ item: BounceQueue.Item, sampleRate: Int, offline: Bool) async throws {
        try? FileManager.default.createDirectory(atPath: item.folder, withIntermediateDirectories: true)
        _ = try await send("ExportMix", queue.exportBody(item, sampleRate: sampleRate, offline: offline), bounceTimeoutMs)
        let paths = BounceQueue.extensions(queue.fileType).map { (item.folder as NSString).appendingPathComponent(item.fileName + "." + $0) }
        let deadline = Date().addingTimeInterval(Double(settleMs) / 1000)
        while !paths.contains(where: { ((try? FileManager.default.attributesOfItem(atPath: $0))?[.size] as? NSNumber)?.intValue ?? 0 > 0 }) {
            guard Date() < deadline else { throw Missing(message: "Pro Tools said it was done, but the file isn't in \(item.folder).") }
            try await Task.sleep(nanoseconds: 200_000_000)
        }
    }

    func stopIfCancelled(_ outcomes: [BounceQueue.Outcome]) throws {
        guard Task.isCancelled else { return }
        log("Stopped at \(BounceQueue.progress(outcomes, total: outcomes.count)). The session that was open stays open.")
        throw AutomationError.stoppedByPanic
    }

    func send(_ command: String, _ body: JSONValue, _ timeoutMs: Int) async throws -> JSONValue {
        let client = self.client
        return try await Self.offThread { try client.send(command, body: body, timeoutMs: timeoutMs) }
    }

    /// The client blocks while Pro Tools works, so it runs on a thread of its own rather than one of Swift's few.
    static func offThread<T: Sendable>(_ work: @escaping @Sendable () throws -> T) async throws -> T {
        try await withCheckedThrowingContinuation { c in
            Thread.detachNewThread { c.resume(with: Swift.Result(catching: work)) }
        }
    }

    static func isCancel(_ e: Error) -> Bool { e is CancellationError || (e as? AutomationError) == .stoppedByPanic }
    static func words(_ e: Error) -> String { (e as? AutomationError)?.userMessage ?? e.localizedDescription }

    /// Pro Tools may give a session's name with or without its extension.
    static func same(_ shown: String, _ name: String) -> Bool {
        let s = shown.lowercased(), n = name.lowercased()
        return s == n || s == n + ".ptx"
    }
}

// MARK: Shared with the Logic queue

extension BounceQueueRunner {
    struct Found {
        /// The session files to print.
        var sessions: [String]
        /// How many older ones, and how many labelled folders, were left out.
        var older: Int, labelled: Int, label: String
    }

    /// The sessions in the folder a step names, or the one session it names.
    static func find(_ given: JSONValue?, which: JSONValue?, skipLabel: JSONValue?, app: BounceQueue.App) throws -> Found {
        let kind = "\(app.name) \(app.session)"
        guard let given = given?.stringValue, !given.isEmpty else { throw AutomationError.invalidStep("Choose a folder of \(kind)s.") }
        let path = (given as NSString).expandingTildeInPath
        let labelName = skipLabel?.stringValue ?? "", label = try FinderLabel.number(skipLabel)
        var isFolder: ObjCBool = false
        guard FileManager.default.fileExists(atPath: path, isDirectory: &isFolder) else { throw AutomationError.actionFailed("There's nothing at \(path).") }
        try SessionFolders.check(path)
        // A Logic project is a folder on disk.
        let isOne = path.lowercased().hasSuffix(app.ending), isMany = isFolder.boolValue && !isOne
        let found = isMany ? try SessionFolders.sessions(in: path, for: app) { url in try label.map { try FinderLabel.has($0, url) } ?? false }
            : isOne ? [SessionFolders.File(path: path, modified: .distantPast)] : []
        let files = found.filter { $0.skippedFolder == nil }.map { (path: $0.path, modified: $0.modified) }
        // Only folders that would have had something to print count as skipped.
        let labelled = Set(found.filter { $0.skippedFolder != nil && !BounceQueue.sessions([($0.path, $0.modified)], newestPerFolder: false, app: app).isEmpty }.compactMap(\.skippedFolder)).count
        let all = BounceQueue.sessions(files, newestPerFolder: false, app: app)
        let sessions = isMany && which?.stringValue != "All" ? BounceQueue.sessions(files, newestPerFolder: true, app: app) : all
        guard !sessions.isEmpty || labelled == 0 else {
            throw AutomationError.actionFailed("Every \(kind) in \(path) \(app == .logic ? "has a \(labelName.lowercased()) label or is in a folder with one" : "is in a folder with a \(labelName.lowercased()) label").")
        }
        guard !sessions.isEmpty else { throw AutomationError.actionFailed("There are no \(kind)s (\(app.ending)) in \(path).") }
        return Found(sessions: sessions, older: all.count - sessions.count, labelled: labelled, label: labelName)
    }

    /// A plan step's value: the plan, and the words to confirm.
    static func planned(_ queue: BounceQueue, summary: String, ctx: RunContext) -> JSONValue {
        ctx.log(summary)
        // Or the key shows the last queue's count while someone reads this one.
        ctx.engine.setState("bounce.progress", .string(BounceQueue.progress([], total: queue.items.count)))
        var o = queue.json.objectValue ?? [:]
        o["summary"] = .string(summary); o["count"] = .number(Double(queue.items.count))
        return .object(o)
    }

    /// Writes the report and gives the queue step's value, or fails with what didn't print.
    static func finished(_ queue: BounceQueue, _ result: Result, ctx: RunContext) throws -> JSONValue {
        for line in queue.report(result.outcomes) { ctx.log(line) }
        let printed = result.outcomes.filter { $0 == .printed }.count
        guard printed == queue.items.count, result.stopped == nil else {
            let bad = zip(queue.items, result.outcomes).filter { $0.1 != .printed }.map(\.0.fileName)
            throw AutomationError.actionFailed(["Printed \(printed) of \(queue.items.count).", bad.isEmpty ? nil : "Not printed: \(BounceQueue.list(bad)).",
                                                result.stopped, "The run log says why for each."].compactMap { $0 }.joined(separator: " "))
        }
        return .object(["printed": .number(Double(printed)), "summary": .string("Printed all \(printed)")])
    }
}

extension BounceQueueRunner {
    static func register(_ r: ActionRegistry) {
        r.register("ptsl.bouncePlan") { step, ctx in
            let fileType = step["fileType"]?.stringValue == "AIFF" ? "AIFF" : "WAV"
            let outputs = PTSL.trackNames(step["outputs"]), buses = PTSL.trackNames(step["buses"])
            guard !outputs.isEmpty || !buses.isEmpty else { throw AutomationError.invalidStep("Name an output or a bus to print, such as Out 1-2.") }
            let found = try find(step["sessions"], which: step["which"], skipLabel: step["skipLabel"], app: .proTools)

            var open: String?
            do { open = try openSession(PTSLClient.shared) }
            catch {
                // A dry run shows the plan without Pro Tools.
                guard ctx.dryRun else { throw error }
                ctx.log("Pro Tools wasn't asked which session is open: \(error.localizedDescription)")
            }
            let queue = BounceQueue.plan(sessions: found.sessions, outputs: outputs, buses: buses, fileType: fileType) { FileManager.default.fileExists(atPath: $0) }
            return planned(queue, summary: queue.summary(openSession: open, skipped: found.older, labelled: found.labelled, label: found.label), ctx: ctx)
        }

        r.register("ptsl.bounceQueue") { step, ctx in
            guard let queue = BounceQueue(json: step["plan"]), !queue.items.isEmpty, queue.app == .proTools else {
                throw AutomationError.invalidStep("Give it a plan from Plan bounces, such as {{plan}}.")
            }
            let engine = ctx.engine
            var runner = BounceQueueRunner()
            runner.log = { ctx.log($0) }
            runner.progress = { engine.setState("bounce.progress", .string($0)) }
            return try finished(queue, try await runner.run(queue, offline: step["offline"]?.boolValue ?? true, closeOpen: step["closeOpen"]?.boolValue ?? false), ctx: ctx)
        }
    }
}

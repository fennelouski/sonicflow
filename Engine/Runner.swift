import Foundation

// MARK: Action plumbing

public protocol ActionHandler: Sendable {
    func perform(_ step: Step, _ ctx: RunContext) async throws -> JSONValue
}

public struct ClosureAction: ActionHandler {
    let body: @Sendable (Step, RunContext) async throws -> JSONValue
    public init(_ body: @escaping @Sendable (Step, RunContext) async throws -> JSONValue) { self.body = body }
    public func perform(_ step: Step, _ ctx: RunContext) async throws -> JSONValue { try await body(step, ctx) }
}

public final class ActionRegistry: @unchecked Sendable {
    private var handlers: [String: ActionHandler] = [:]
    private let lock = NSLock()
    public init() {}

    public func register(_ name: String, _ handler: ActionHandler) {
        lock.lock(); handlers[name] = handler; lock.unlock()
    }
    public func register(_ name: String, _ body: @escaping @Sendable (Step, RunContext) async throws -> JSONValue) {
        register(name, ClosureAction(body))
    }
    public func handler(_ name: String) -> ActionHandler? {
        lock.lock(); defer { lock.unlock() }; return handlers[name]
    }
    public var names: [String] { lock.lock(); defer { lock.unlock() }; return handlers.keys.sorted() }
}

/// Services the engine needs from whoever hosts it: the Mac app, the CLI or a test.
public protocol AutomationHost: AnyObject, Sendable {
    /// Installed version of an app, read from its bundle. Nil when not installed or unknown.
    func appVersion(_ bundleID: String) -> String?
    /// Asks for an input mid-run. Throws `AutomationError.cancelledByUser` on cancel.
    func prompt(_ input: CommandInput, commandName: String) async throws -> JSONValue
    /// Called by the panic key: release held keys and mouse buttons.
    func releaseHeldInputs()
    /// Saves a screenshot of the target app's front window. Returns false when not allowed.
    func captureFailureScreenshot(app: String?, to url: URL) -> Bool
    /// Undo safety: save or snapshot the session before a destructive command.
    func prepareForDestructiveCommand(app: String?) async
    /// Per-Mac variables, such as a room's bounce folder.
    func machineVariables() -> [String: JSONValue]
    /// Shows a deck on Stream Decks: all of them, or the one with this name. Returns what was done.
    func showDeck(_ deck: String, on device: String?) async throws -> String
    /// Asks on a Stream Deck's keys. Nil when no Stream Deck can show it, so the step asks on screen instead.
    func chooseOnHardware(prompt: String, options: [String], device: String?) async throws -> String?
    /// The shortcuts a running app's menus show. Nil when they can't be read.
    func menuShortcuts(app: String) -> [MenuShortcut]?
}

public extension AutomationHost {
    func appVersion(_ bundleID: String) -> String? { nil }
    func releaseHeldInputs() {}
    func captureFailureScreenshot(app: String?, to url: URL) -> Bool { false }
    func prepareForDestructiveCommand(app: String?) async {}
    func machineVariables() -> [String: JSONValue] { [:] }
    func showDeck(_ deck: String, on device: String?) async throws -> String {
        throw AutomationError.invalidStep("Decks can only be shown from the SonicFlow app.")
    }
    func chooseOnHardware(prompt: String, options: [String], device: String?) async throws -> String? { nil }
    func menuShortcuts(app: String) -> [MenuShortcut]? { nil }
}

/// Runs JavaScript commands. Provided by ScriptAPI on macOS.
public protocol ScriptRunner: Sendable {
    func run(source: String, ctx: RunContext) async throws
}

// MARK: Run records

public struct StepRecord: Codable, Hashable, Sendable, Identifiable {
    public enum Status: String, Codable, Sendable { case pending, running, passed, failed, skipped, dry }
    public var id: String { index }
    /// "4", or "3.2" for the second step inside step 3.
    public var index: String
    public var action: String
    public var summary: String
    public var status: Status
    public var durationMs: Int
    public var attempts: Int
    public var matchedTarget: String?
    public var message: String?
    public var suggestion: String?
    public var screenshot: String?
    /// The script line that made this step, for script commands.
    public var line: Int? = nil
}

public struct RunRecord: Codable, Hashable, Sendable, Identifiable {
    public enum Status: String, Codable, Sendable { case queued, running, passed, passedWithErrors, failed, stopped, cancelled }
    public var id: String
    public var commandID: String
    public var commandName: String
    public var app: String?
    public var trigger: String?
    public var dryRun: Bool
    public var startedAt: Date
    public var finishedAt: Date?
    public var status: Status
    public var steps: [StepRecord]
    public var totalSteps: Int
    public var failure: Failure?
    public var messages: [String]
    /// The command's variables when it finished, only when asked for with `RunOptions.returnVariables`. Never kept
    /// in the run log, since they can hold anything a command read.
    public var variables: [String: JSONValue]? = nil
    /// The script line that wrote each of `messages`, 0 where none did; nil when no message has one.
    public var messageLines: [Int]? = nil

    /// The script line that wrote message `i`, if a script's log() did.
    public func messageLine(_ i: Int) -> Int? {
        guard let lines = messageLines, i < lines.count, lines[i] > 0 else { return nil }
        return lines[i]
    }

    public struct Failure: Codable, Hashable, Sendable {
        public var stepIndex: String
        public var message: String
        public var suggestion: String
        /// The control the step wanted, when it wasn't found.
        public var wanted: Target? = nil
        /// Controls in the window that come closest to `wanted`, best first.
        public var nearby: [Target]? = nil

        /// Zero-based position of the top-level step that failed: "3.2" is inside the third step. Nil before any step ran.
        public var topLevelStep: Int? {
            guard let first = stepIndex.split(separator: ".").first, let n = Int(first), n >= 1 else { return nil }
            return n - 1
        }
    }

    public var durationMs: Int { Int(((finishedAt ?? Date()).timeIntervalSince(startedAt)) * 1000) }

    /// "Stopped at step 4 of 6"
    public var headline: String {
        switch status {
        case .failed:
            if failure?.stepIndex == "0" { return "Didn't start" }
            // A script's steps aren't known beforehand, so there's no total to count to.
            if totalSteps == 0 { return steps.isEmpty ? "Stopped" : "Stopped after \(StepCount.text(steps.count))" }
            return "Stopped at step \(failure?.stepIndex ?? "?") of \(totalSteps)"
        case .passedWithErrors: return "\(StepCount.text(totalSteps == 0 ? steps.count : totalSteps)), some failed"
        case .stopped: return "Ended early"
        case .cancelled: return "Cancelled"
        case .queued: return "Waiting"
        case .running: return "Running"
        case .passed:
            let retried = steps.filter { $0.attempts > 1 }
            if let r = retried.first { return "Retried step \(r.index) \(r.attempts - 1 == 1 ? "once" : "\(r.attempts - 1) times")" }
            return totalSteps == 0 && steps.isEmpty ? "Done" : StepCount.text(totalSteps == 0 ? steps.count : totalSteps)
        }
    }
}

enum StepCount {
    static func text(_ n: Int) -> String { n == 1 ? "1 step" : "\(n) steps" }
}

public enum EngineEvent: Sendable {
    case runStarted(RunRecord)
    case stepStarted(runID: String, StepRecord)
    case stepFinished(runID: String, StepRecord)
    case runFinished(RunRecord)
    case stateChanged(key: String, value: JSONValue)
}

public enum StepDecision: Sendable { case run, skip, stop }

public struct RunOptions: Sendable {
    public var dryRun: Bool
    public var inputs: [String: JSONValue]
    public var trigger: String?
    /// Called before each step for step-through. Return .skip or .stop to control the run.
    public var stepGate: (@Sendable (StepRecord) async -> StepDecision)?
    /// Skips the pack review check. Set only after the user approves.
    public var reviewed: Bool
    /// Run from here: the top-level step to start at, counted from 1 as the editor numbers them.
    /// Earlier steps are shown as skipped, and anything they would have saved isn't set.
    public var startAtStep: Int?
    /// Return the command's variables, less this Mac's own unless the command changed them, in the run record, for `sonicflow-cli run --json`.
    public var returnVariables: Bool

    public init(dryRun: Bool = false, inputs: [String: JSONValue] = [:], trigger: String? = nil,
                stepGate: (@Sendable (StepRecord) async -> StepDecision)? = nil, reviewed: Bool = false,
                startAtStep: Int? = nil, returnVariables: Bool = false) {
        self.dryRun = dryRun; self.inputs = inputs; self.trigger = trigger; self.stepGate = stepGate; self.reviewed = reviewed
        self.startAtStep = startAtStep; self.returnVariables = returnVariables
    }
}

// MARK: Run context

public final class RunContext: @unchecked Sendable {
    public let runID: String
    public let command: Command
    public let dryRun: Bool
    public unowned let engine: Engine
    public var host: AutomationHost { engine.host }
    private let lock = NSLock()
    private var _variables: [String: JSONValue]
    /// The timeout for the step being run, from the step or the action's default.
    public internal(set) var timeoutMs: Int = Engine.defaultTimeoutMs
    public internal(set) var stepIndex: String = ""
    /// Description of the control the step matched, reported in the run log.
    public var matchedTarget: String?
    /// Controls that were in the window when the step's control wasn't found, set by whoever looked. The failure
    /// card offers the closest as "Use this one" (StepRepair).
    public var nearbyControls: [Target]?

    init(runID: String, command: Command, dryRun: Bool, engine: Engine, variables: [String: JSONValue]) {
        self.runID = runID; self.command = command; self.dryRun = dryRun; self.engine = engine; self._variables = variables
    }

    public var variables: [String: JSONValue] {
        get { lock.lock(); defer { lock.unlock() }; return _variables }
        set { lock.lock(); _variables = newValue; lock.unlock() }
    }
    public func set(_ key: String, _ value: JSONValue) { lock.lock(); _variables[key] = value; lock.unlock() }

    public var deadline: Date { Date().addingTimeInterval(Double(timeoutMs) / 1000) }

    var options = RunOptions()
    private var _fixCache: [String: [LabelFix]] = [:]
    var fixCache: [String: [LabelFix]] {
        get { lock.lock(); defer { lock.unlock() }; return _fixCache }
        set { lock.lock(); _fixCache = newValue; lock.unlock() }
    }
    /// Set in a dry run once a step that changes something has been previewed instead of run. From then on the
    /// screen may not be what later steps expect: a dialog that a click would open never opened.
    private var _previewedChange = false
    /// Set once a step has clicked, typed or pressed something, so a text field with the cursor in it may be the command's own doing.
    private var _hasActed = false
    var hasActed: Bool {
        get { lock.lock(); defer { lock.unlock() }; return _hasActed }
        set { lock.lock(); _hasActed = newValue; lock.unlock() }
    }

    /// Why a key step shouldn't press `chord` now: as a command's first step it would be typed into a field that someone
    /// is still editing, such as a track's name. Nil when it's fine.
    public func typingProblem(_ chord: KeyChord, app: String, isEditing: () -> Bool) -> String? {
        guard !hasActed, case .macro = command.kind, TypingGuard.insertsText(chord), isEditing() else { return nil }
        return "The cursor is in a text field in \(app), so \(chord.display) would be typed there. Press Return or click elsewhere, then run it again."
    }

    var previewedChange: Bool {
        get { lock.lock(); defer { lock.unlock() }; return _previewedChange }
        set { lock.lock(); _previewedChange = newValue; lock.unlock() }
    }
    private var scriptSteps = 0
    func nextScriptStep() -> Int { lock.lock(); defer { lock.unlock() }; scriptSteps += 1; return scriptSteps }

    public func log(_ message: String, line: Int? = nil) { engine.appendMessage(runID: runID, message, line: line) }

    public func checkCancelled() throws {
        if Task.isCancelled { throw AutomationError.stoppedByPanic }
    }

    /// Polls `check` every `intervalMs` until it returns a value or the step's timeout passes.
    public func poll<T>(intervalMs: Int = 50, timeoutMs: Int? = nil, _ check: () async throws -> T?) async throws -> T? {
        let end = Date().addingTimeInterval(Double(timeoutMs ?? self.timeoutMs) / 1000)
        repeat {
            try checkCancelled()
            if let v = try await check() { return v }
            try await Task.sleep(nanoseconds: UInt64(intervalMs) * 1_000_000)
        } while Date() < end
        return try await check()
    }
}

struct FlowStop: Error { var message: String? }
struct StepFailed: Error { var error: Error; var index: String; var failMessage: String? = nil }

// MARK: Engine

/// Runs commands: resolves them, checks requirements, collects inputs, runs steps in order on a background
/// task, retries, follows onError, records every step and publishes live state.
public final class Engine: @unchecked Sendable {
    public static let defaultTimeoutMs = 5000
    /// Shown on dry-run steps that depend on an earlier step that was only previewed.
    public static let notCheckedMessage = "Not checked: an earlier step was only previewed, so what this step looks for may not be on screen yet."
    public static let maxDepth = 10
    public static let retryDelayMs = 250

    public let registry: ActionRegistry
    public let host: AutomationHost
    public var resolve: @Sendable (String) -> Command?
    public var needsReview: @Sendable (Command) -> Bool = { _ in false }
    /// Renamed labels from the library and installed packs, applied to menu, UI and window steps.
    public var labelFixes: @Sendable () -> [LabelFix] = { [] }
    public var scriptRunner: ScriptRunner?
    public var logStore: RunLogStore?
    public var onEvent: (@Sendable (EngineEvent) -> Void)?

    private let lock = NSLock()
    private var queueTails: [String: Task<RunRecord, Never>] = [:]
    private var activeTasks: [String: Task<RunRecord, Never>] = [:]
    private var records: [String: RunRecord] = [:]
    private var _state: [String: JSONValue] = [:]

    public init(registry: ActionRegistry, host: AutomationHost, resolve: @escaping @Sendable (String) -> Command?) {
        self.registry = registry; self.host = host; self.resolve = resolve
    }

    /// Live state that decks and surfaces read, such as "command.<id>.running".
    public var state: [String: JSONValue] { lock.lock(); defer { lock.unlock() }; return _state }

    public func setState(_ key: String, _ value: JSONValue) {
        lock.lock()
        let changed = _state[key] != value
        _state[key] = value
        lock.unlock()
        if changed { onEvent?(.stateChanged(key: key, value: value)) }
    }

    public var runningRecords: [RunRecord] {
        lock.lock(); defer { lock.unlock() }
        return records.values.filter { $0.status == .running || $0.status == .queued }.sorted { $0.startedAt < $1.startedAt }
    }

    // MARK: Running

    public func run(commandID: String, options: RunOptions = RunOptions()) async -> RunRecord {
        switch resolveRef(commandID) {
        case .success(let (command, presetInputs)):
            var options = options
            options.inputs = presetInputs.merging(options.inputs) { _, given in given }
            return await run(command, options: options)
        case .failure(let e):
            var r = RunRecord(id: IDGenerator.make(), commandID: commandID, commandName: commandID, app: nil, trigger: options.trigger,
                              dryRun: options.dryRun, startedAt: Date(), finishedAt: Date(), status: .failed, steps: [], totalSteps: 0,
                              failure: nil, messages: [])
            r.failure = .init(stepIndex: "0", message: e.userMessage, suggestion: e.suggestion)
            logStore?.append(r)
            onEvent?(.runFinished(r))
            return r
        }
    }

    /// Looks up `commandID` or `commandID#preset`. A preset comes back as the command named for it,
    /// with its values as inputs.
    public func resolveRef(_ ref: String) -> Result<(Command, [String: JSONValue]), AutomationError> {
        let r = CommandRef(ref)
        guard let command = resolve(r.commandID) else { return .failure(.commandNotFound(r.commandID)) }
        guard let key = r.presetKey else { return .success((command, [:])) }
        guard let preset = command.preset(key) else { return .failure(.presetNotFound(command: command.name, preset: key)) }
        return .success((command.applying(preset), preset.inputs))
    }

    /// Runs one read-only action outside any run, for state watches: no run log, no queue, no label fixes.
    /// Refuses actions that change something.
    public func query(_ action: String, _ params: [String: JSONValue], app: String?, timeoutMs: Int = 1500) async throws -> JSONValue {
        if let spec = ActionCatalog.byName[action], spec.sideEffect { throw AutomationError.invalidStep("\(action) changes something, so it can't be watched.") }
        guard let handler = registry.handler(action) else {
            if ActionCatalog.byName[action]?.macOnly == true { throw AutomationError.unsupportedOnThisPlatform(action) }
            throw AutomationError.unknownAction(action)
        }
        let command = Command(id: "state-watch", name: "State watch", app: app, steps: [])
        let ctx = RunContext(runID: "watch-" + IDGenerator.make(), command: command, dryRun: false, engine: self, variables: [:])
        ctx.timeoutMs = timeoutMs
        return try await Engine.withTimeout(ms: timeoutMs + 500) { try await handler.perform(Step(action: action, params), ctx) }
    }

    /// Only one command runs per app at a time by default. Others queue behind it.
    public func run(_ command: Command, options: RunOptions = RunOptions()) async -> RunRecord {
        let runID = IDGenerator.make()
        let key = command.app ?? "_any"
        let task: Task<RunRecord, Never> = locked {
            let previous = queueTails[key]
            let task = Task<RunRecord, Never> { [weak self] in
                _ = await previous?.value
                guard let self else { return RunRecord.cancelled(command, runID) }
                if Task.isCancelled { return self.finishCancelled(command, runID, options) }
                return await self.execute(command, runID: runID, options: options)
            }
            queueTails[key] = task
            activeTasks[runID] = task
            return task
        }
        let result = await task.value
        locked {
            activeTasks[runID] = nil
            if queueTails[key] == task { queueTails[key] = nil }
        }
        return result
    }

    /// Stops one run, such as from the running indicator's Stop button. Held keys are released.
    public func cancel(runID: String) {
        let task = locked { activeTasks[runID] }
        task?.cancel()
        host.releaseHeldInputs()
    }

    /// Panic key: stops every running command, clears the queue and releases any held keys.
    public func panic() {
        lock.lock()
        let tasks = Array(activeTasks.values)
        activeTasks = [:]
        queueTails = [:]
        lock.unlock()
        tasks.forEach { $0.cancel() }
        host.releaseHeldInputs()
    }

    @discardableResult
    private func locked<T>(_ body: () -> T) -> T { lock.lock(); defer { lock.unlock() }; return body() }

    private func finishCancelled(_ c: Command, _ runID: String, _ o: RunOptions) -> RunRecord {
        var r = RunRecord.cancelled(c, runID)
        r.trigger = o.trigger
        r.dryRun = o.dryRun
        logStore?.append(r)
        onEvent?(.runFinished(r))
        return r
    }

    func appendMessage(runID: String, _ m: String, line: Int? = nil) {
        lock.lock(); defer { lock.unlock() }
        guard var r = records[runID] else { return }
        r.messages.append(m)
        if let line, line > 0 || r.messageLines != nil {
            var lines = r.messageLines ?? Array(repeating: 0, count: r.messages.count - 1)
            lines.append(max(0, line))
            r.messageLines = lines
        } else if r.messageLines != nil {
            r.messageLines?.append(0)
        }
        records[runID] = r
    }

    private func update(_ runID: String, _ body: (inout RunRecord) -> Void) -> RunRecord? {
        lock.lock(); defer { lock.unlock() }
        guard var r = records[runID] else { return nil }
        body(&r)
        records[runID] = r
        return r
    }

    func execute(_ command: Command, runID: String, options: RunOptions) async -> RunRecord {
        var record = RunRecord(id: runID, commandID: command.id, commandName: command.name, app: command.app, trigger: options.trigger,
                               dryRun: options.dryRun, startedAt: Date(), finishedAt: nil, status: .running, steps: [],
                               totalSteps: command.steps.filter { !$0.disabled }.count, failure: nil, messages: [])
        locked { records[runID] = record }
        onEvent?(.runStarted(record))
        setState("command.\(command.id).running", true)
        if !options.dryRun, state["command.\(command.id).failed"]?.boolValue == true { setState("command.\(command.id).failed", false) }

        var vars = host.machineVariables()
        let ctx = RunContext(runID: runID, command: command, dryRun: options.dryRun, engine: self, variables: vars)
        ctx.options = options
        var status: RunRecord.Status = .passed
        var failure: RunRecord.Failure?

        do {
            if !options.reviewed && !options.dryRun && needsReview(command) {
                throw StepFailed(error: AutomationError.needsReview(command.name), index: "0")
            }
            do { try checkRequirements(command) } catch where options.dryRun {
                // A dry run previews the steps even when the app isn't installed here.
                ctx.log("Note: " + (((error as? StepFailed)?.error as? AutomationError)?.userMessage ?? "\(error)"))
            }
            vars = try await collectInputs(command, provided: options.inputs, dryRun: options.dryRun)
            for (k, v) in vars { ctx.set(k, v) }
            if command.destructive && !options.dryRun { await host.prepareForDestructiveCommand(app: command.app) }

            switch command.kind {
            case .macro:
                if let start = options.startAtStep, start > 1 {
                    let count = command.steps.filter { !$0.disabled }.count
                    guard start <= count else {
                        throw StepFailed(error: AutomationError.noSuchStep(start: start, count: count), index: "0")
                    }
                    ctx.log("Started from step \(start). Steps 1 to \(start - 1) were skipped, so anything they save isn't set.")
                }
                try await runSteps(command.steps, prefix: "", ctx: ctx, options: options, onError: command.onError,
                                   startAt: options.startAtStep ?? 1)
            case .script(let source):
                guard let runner = scriptRunner else { throw StepFailed(error: AutomationError.unsupportedOnThisPlatform("Scripts"), index: "1") }
                if options.dryRun {
                    ctx.log("Dry run: scripts are checked for syntax only.")
                } else {
                    do { try await runner.run(source: source, ctx: ctx) }
                    catch let e as StepFailed { throw e }
                    catch { throw StepFailed(error: error, index: "1") }
                }
            }
            if update(runID, { _ in })?.steps.contains(where: { $0.status == .failed }) == true { status = .passedWithErrors }
        } catch let stop as FlowStop {
            status = .stopped
            if let m = stop.message { ctx.log(m) }
        } catch let failed as StepFailed {
            let e = failed.error as? AutomationError ?? .actionFailed(failed.error.localizedDescription)
            if e == .stoppedByPanic || Task.isCancelled { status = .cancelled }
            else if e == .cancelledByUser { status = .cancelled }
            else { status = .failed }
            if let own = failed.failMessage, status == .failed {
                // The step's own words first; what went wrong, and how to fix it, after.
                failure = .init(stepIndex: failed.index, message: own, suggestion: e.userMessage + (e.suggestion.isEmpty ? "" : " " + e.suggestion))
            } else {
                failure = .init(stepIndex: failed.index, message: e.userMessage, suggestion: e.suggestion)
            }
            if status == .failed, case .elementNotFound(let wanted, _, _) = e, let controls = ctx.nearbyControls {
                let near = StepRepair.closest(to: wanted, among: controls)
                if !near.isEmpty { failure?.wanted = wanted; failure?.nearby = near }
            }
            if status == .failed, case .cleanup(let cleanupID) = command.onError, cleanupID != command.id {
                ctx.log("Running cleanup command \(cleanupID)")
                if let cleanup = resolve(cleanupID) {
                    _ = try? await runSteps(cleanup.steps, prefix: "cleanup.", ctx: ctx, options: options, onError: .continue)
                }
            }
        } catch {
            status = Task.isCancelled ? .cancelled : .failed
            let e = error as? AutomationError ?? .actionFailed(error.localizedDescription)
            failure = .init(stepIndex: "0", message: e.userMessage, suggestion: e.suggestion)
        }

        record = update(runID) {
            $0.status = status
            $0.failure = failure
            $0.finishedAt = Date()
        } ?? record
        locked { records[runID] = nil }
        setState("command.\(command.id).running", false)
        setState("command.\(command.id).lastStatus", .string(status.rawValue))
        // Keys show a failed look for a real run that failed; a dry run or a stop doesn't count.
        if !options.dryRun && status == .failed { setState("command.\(command.id).failed", true) }
        logStore?.append(record)
        onEvent?(.runFinished(record))
        guard options.returnVariables else { return record }
        var returned = record
        let machine = host.machineVariables()
        returned.variables = ctx.variables.filter { machine[$0.key] != $0.value }
        return returned
    }

    func checkRequirements(_ command: Command) throws {
        guard let req = command.requires?.appVersion, let app = command.app else { return }
        let found = host.appVersion(app)
        guard let v = found, VersionRequirement.satisfies(v, req) else {
            throw StepFailed(error: AutomationError.requirementNotMet(app: app, required: req, found: found), index: "0")
        }
    }

    func collectInputs(_ command: Command, provided: [String: JSONValue], dryRun: Bool) async throws -> [String: JSONValue] {
        var out = provided
        for input in command.inputs where out[input.key] == nil {
            if dryRun { out[input.key] = input.defaultValue ?? .string(""); continue }
            do { out[input.key] = try await host.prompt(input, commandName: command.name) }
            catch { throw StepFailed(error: error, index: "0") }
        }
        return out
    }

    // MARK: Steps

    /// Scripts call actions through this, so each call shows in the run log as a numbered step.
    /// Throws an error that the engine reports with the step's number if the script doesn't catch it.
    public func runScriptStep(_ step: Step, line: Int? = nil, ctx: RunContext) async throws -> JSONValue {
        let n = ctx.nextScriptStep()
        ctx.set("result", .null)
        try await runStep(step, index: String(n), ctx: ctx, options: ctx.options, onError: .stop, scriptLine: line)
        return ctx.variables["result"] ?? .null
    }

    /// The plain message for an error thrown by `runScriptStep`, for script catch blocks.
    public static func message(for error: Error) -> String {
        let inner = (error as? StepFailed)?.error ?? error
        return (inner as? AutomationError)?.userMessage ?? inner.localizedDescription
    }

    /// Fixes for this app at its installed version, looked up once per run and app.
    func activeFixes(app: String?, ctx: RunContext) -> [LabelFix] {
        guard let app else { return [] }
        if let cached = ctx.fixCache[app] { return cached }
        let all = labelFixes().filter { $0.app.caseInsensitiveCompare(app) == .orderedSame }
        let version = all.isEmpty ? nil : host.appVersion(app)
        let active = all.filter { $0.applies(app: app, version: version) }
        ctx.fixCache[app] = active
        return active
    }

    func runSteps(_ steps: [Step], prefix: String, ctx: RunContext, options: RunOptions, onError: OnError, startAt: Int = 1) async throws {
        var n = 0
        for step in steps where !step.disabled {
            n += 1
            let index = prefix + String(n)
            if n < startAt {
                let rec = StepRecord(index: index, action: step.action, summary: StepDescriber.describe(step), status: .skipped,
                                     durationMs: 0, attempts: 0, matchedTarget: nil, message: "Before the step this run started from.",
                                     suggestion: nil, screenshot: nil)
                record(ctx.runID, rec); onEvent?(.stepFinished(runID: ctx.runID, rec))
                continue
            }
            if let range = step.appVersions {
                let app = step["app"]?.stringValue ?? ctx.command.app
                let found = app.flatMap { host.appVersion($0) }
                guard let app, let found else {
                    let err = StepFailed(error: AutomationError.requirementNotMet(app: app ?? "the app", required: range, found: nil), index: index)
                    let rec = StepRecord(index: index, action: step.action, summary: StepDescriber.describe(step), status: .failed,
                                         durationMs: 0, attempts: 0, matchedTarget: nil,
                                         message: "This step is only for \(app.map(AppNames.display) ?? "the app") \(range), and its version couldn't be read.",
                                         suggestion: nil, screenshot: nil)
                    record(ctx.runID, rec); onEvent?(.stepFinished(runID: ctx.runID, rec))
                    throw err
                }
                if !VersionRequirement.satisfies(found, range) {
                    let rec = StepRecord(index: index, action: step.action, summary: StepDescriber.describe(step), status: .skipped,
                                         durationMs: 0, attempts: 0, matchedTarget: nil,
                                         message: "Only for \(AppNames.display(app)) \(range); this Mac has \(found).",
                                         suggestion: nil, screenshot: nil)
                    record(ctx.runID, rec); onEvent?(.stepFinished(runID: ctx.runID, rec))
                    continue
                }
            }
            do {
                try await runStep(step, index: index, ctx: ctx, options: options, onError: onError)
            } catch let failed as StepFailed {
                if onError == .continue, (failed.error as? AutomationError) != .stoppedByPanic, !Task.isCancelled { continue }
                throw failed
            }
        }
    }

    func runStep(_ step: Step, index: String, ctx: RunContext, options: RunOptions, onError: OnError, scriptLine: Int? = nil) async throws {
        if Task.isCancelled { throw StepFailed(error: AutomationError.stoppedByPanic, index: index) }
        let vars = ctx.variables
        let rendered: Step = {
            // Calculate reads its own names, so a name that isn't set is an error there, not an empty gap.
            let own = step.action == "system.calculate" ? ["expression"] : []
            let r = Step(json: Template.render(.object(step.json), vars, skipKeys: Set(Step.nestedKeys + ["condition"] + own)))
            guard LabelFixer.covers(r.action) else { return r }
            let (fixedStep, notes) = LabelFixer.apply(activeFixes(app: r["app"]?.stringValue ?? ctx.command.app, ctx: ctx), to: r)
            for n in notes { ctx.log("Step \(index): " + n) }
            return fixedStep
        }()
        let spec = ActionCatalog.spec(step.action)
        var rec = StepRecord(index: index, action: step.action, summary: StepDescriber.describe(rendered), status: .running,
                             durationMs: 0, attempts: 0, matchedTarget: nil, message: nil, suggestion: nil, screenshot: nil,
                             line: scriptLine)

        if let gate = options.stepGate {
            switch await gate(rec) {
            case .run: break
            case .skip:
                rec.status = .skipped
                record(ctx.runID, rec); onEvent?(.stepFinished(runID: ctx.runID, rec))
                return
            case .stop: throw FlowStop(message: "Stopped while stepping through at step \(index).")
            }
        }

        record(ctx.runID, rec)
        onEvent?(.stepStarted(runID: ctx.runID, rec))
        let started = Date()
        ctx.stepIndex = index
        ctx.timeoutMs = step.timeoutMs ?? spec?.defaultTimeoutMs ?? Engine.defaultTimeoutMs
        ctx.matchedTarget = nil
        ctx.nearbyControls = nil

        func finish(_ status: StepRecord.Status, _ error: AutomationError? = nil) {
            rec.status = status
            rec.durationMs = Int(Date().timeIntervalSince(started) * 1000)
            rec.matchedTarget = ctx.matchedTarget
            if let error { rec.message = error.userMessage; rec.suggestion = error.suggestion }
            record(ctx.runID, rec)
            onEvent?(.stepFinished(runID: ctx.runID, rec))
        }

        do {
            if step.action.hasPrefix("flow.") {
                rec.attempts = 1
                try await runFlow(step, rendered: rendered, index: index, ctx: ctx, options: options, onError: onError)
                finish(.passed)
                return
            }
            // A dry run previews side-effect steps without running them, so it works even where the action can't.
            if ctx.dryRun, let spec, spec.release == "V1", (spec.sideEffect && !spec.dryRunAware) || registry.handler(step.action) == nil {
                rec.attempts = 0
                if spec.sideEffect { ctx.previewedChange = true }
                // A key press can't be tried without pressing it, but the app's menus say what the shortcut is for.
                if step.action == "keys.press", let app = rendered["app"]?.stringValue ?? ctx.command.app,
                   let chord = (rendered["key"]?.stringValue ?? rendered["keys"]?.stringValue).flatMap(KeyChord.init(parsing:)) {
                    let menu = MenuShortcuts.menu(of: rendered)
                    rec.message = menu.isEmpty ? MenuShortcuts.note(for: chord, app: AppNames.display(app), menus: host.menuShortcuts(app: app))
                        : "Chooses \(menu.joined(separator: " > ")) if \(AppNames.display(app)) has it, and presses \(chord.display) if not."
                }
                finish(.dry)
                return
            }
            // A wait after a previewed change waits for something the preview never caused, so it isn't checked.
            if ctx.dryRun, ctx.previewedChange, step.action.hasPrefix("wait."), spec?.macOnly ?? false {
                rec.attempts = 0
                rec.message = Engine.notCheckedMessage
                finish(.dry)
                return
            }
            guard let handler = registry.handler(step.action) else {
                if let spec, spec.release != "V1" { throw AutomationError.actionFailed("\(spec.group) > \(spec.title) ships in \(spec.release).") }
                if spec?.macOnly == true { throw AutomationError.unsupportedOnThisPlatform("\(spec!.group) > \(spec!.title)") }
                throw AutomationError.unknownAction(step.action)
            }
            if ctx.dryRun, spec?.sideEffect ?? true, !(spec?.dryRunAware ?? false) {
                rec.attempts = 0
                ctx.previewedChange = true
                finish(.dry)
                return
            }
            let attempts = max(0, step.retries) + 1
            var lastError: Error?
            for attempt in 1...attempts {
                rec.attempts = attempt
                do {
                    let hardCap = ctx.timeoutMs + 2000
                    let result = try await Engine.withTimeout(ms: hardCap) { try await handler.perform(rendered, ctx) }
                    if spec?.sideEffect ?? true, !step.action.hasPrefix("app.") { ctx.hasActed = true }
                    if let name = rendered.saveAs { ctx.set(name, result) }
                    ctx.set("result", result)
                    lastError = nil
                    break
                } catch {
                    if Task.isCancelled { throw AutomationError.stoppedByPanic }
                    if let a = error as? AutomationError, a == .cancelledByUser || a == .stoppedByPanic { throw a }
                    lastError = error
                    if attempt < attempts { try? await Task.sleep(nanoseconds: UInt64(Engine.retryDelayMs) * 1_000_000) }
                }
            }
            if let lastError { throw lastError }
            if ctx.dryRun, spec?.sideEffect ?? true { ctx.previewedChange = true }
            finish(ctx.dryRun ? .dry : .passed)
        } catch let flow as FlowStop {
            finish(.passed)
            throw flow
        } catch let nested as StepFailed {
            finish(.failed, nested.error as? AutomationError ?? .actionFailed(nested.error.localizedDescription))
            // A block's own message speaks for the steps inside it that have none.
            throw StepFailed(error: nested.error, index: nested.index, failMessage: nested.failMessage ?? step.failMessage)
        } catch {
            let e = error as? AutomationError ?? .actionFailed(error.localizedDescription)
            // After a previewed change, a control or window that isn't there yet may be one the change would bring up.
            // So may a value: Next number or Calculate on a name a previewed window would have given is empty.
            let pure = spec.map { !$0.sideEffect && !$0.macOnly } ?? false
            if ctx.dryRun, ctx.previewedChange, e.isMissingOnScreen || (pure && { if case .invalidStep = e { return true }; return false }()) {
                rec.message = Engine.notCheckedMessage + " (" + e.userMessage + ")"
                finish(.dry)
                return
            }
            if step.optional, e != .stoppedByPanic, e != .cancelledByUser {
                rec.message = "Optional step skipped: " + e.userMessage
                finish(.skipped)
                return
            }
            finish(.failed, e)
            if e != .stoppedByPanic, e != .cancelledByUser, !ctx.dryRun {
                let shot = (logStore?.screenshotsURL ?? FileManager.default.temporaryDirectory)
                    .appendingPathComponent("\(ctx.runID)-\(index).png")
                if host.captureFailureScreenshot(app: ctx.command.app, to: shot) {
                    rec.screenshot = shot.path
                    record(ctx.runID, rec)
                }
            }
            throw StepFailed(error: e, index: index, failMessage: step.failMessage)
        }
    }

    private func record(_ runID: String, _ rec: StepRecord) {
        _ = update(runID) { r in
            if let i = r.steps.firstIndex(where: { $0.index == rec.index }) { r.steps[i] = rec } else { r.steps.append(rec) }
        }
    }

    // MARK: Flow

    func runFlow(_ step: Step, rendered: Step, index: String, ctx: RunContext, options: RunOptions, onError: OnError) async throws {
        let prefix = index + "."
        switch step.action {
        case "flow.if":
            let ok = try await evaluate(step["condition"] ?? .bool(true), ctx: ctx)
            try await runSteps(step.nested(ok ? "then" : "else"), prefix: prefix, ctx: ctx, options: options, onError: onError)
        case "flow.repeat":
            let times = max(0, rendered["times"]?.intValue ?? 0)
            for i in 0..<times {
                ctx.set("index", .number(Double(i)))
                ctx.set("iteration", .number(Double(i + 1)))
                try await runSteps(step.nested("steps"), prefix: "\(prefix)\(i + 1).", ctx: ctx, options: options, onError: onError)
            }
        case "flow.forEach":
            let items = rendered["items"]?.arrayValue
                ?? rendered["items"]?.stringValue.flatMap { s in (try? JSONValue.decode(s))?.arrayValue ?? s.split(separator: ",").map { .string($0.trimmingCharacters(in: .whitespaces)) } }
                ?? []
            let name = rendered["as"]?.stringValue ?? "item"
            for (i, item) in items.enumerated() {
                ctx.set(name, item)
                ctx.set("index", .number(Double(i)))
                ctx.set("iteration", .number(Double(i + 1)))
                try await runSteps(step.nested("steps"), prefix: "\(prefix)\(i + 1).", ctx: ctx, options: options, onError: onError)
            }
        case "flow.runCommand":
            let other: Command, presetInputs: [String: JSONValue]
            switch resolveRef(rendered["command"]?.stringValue ?? "") {
            case .success(let found): (other, presetInputs) = found
            case .failure(let e): throw e
            }
            let depth = (ctx.variables["__depth"]?.intValue ?? 0) + 1
            guard depth <= Engine.maxDepth else { throw AutomationError.invalidStep("Commands call each other more than \(Engine.maxDepth) levels deep.") }
            var inputs = presetInputs.merging(rendered["inputs"]?.objectValue ?? [:]) { _, given in given }
            for input in other.inputs where inputs[input.key] == nil {
                inputs[input.key] = ctx.dryRun ? (input.defaultValue ?? "") : try await host.prompt(input, commandName: other.name)
            }
            let saved = ctx.variables
            ctx.variables = host.machineVariables().merging(inputs) { _, b in b }.merging(["__depth": .number(Double(depth))]) { _, b in b }
            defer { ctx.variables = saved }
            if case .script(let src) = other.kind {
                guard let runner = scriptRunner else { throw AutomationError.unsupportedOnThisPlatform("Scripts") }
                ctx.hasActed = true
                if !ctx.dryRun { try await runner.run(source: src, ctx: ctx) }
            } else {
                try await runSteps(other.steps, prefix: prefix, ctx: ctx, options: options, onError: other.onError)
            }
        case "flow.stop":
            throw FlowStop(message: rendered["message"]?.stringValue)
        case "flow.try":
            do {
                try await runSteps(step.nested("steps"), prefix: prefix, ctx: ctx, options: options, onError: .stop)
            } catch let f as StepFailed where (f.error as? AutomationError) != .stoppedByPanic && !Task.isCancelled {
                let message = (f.error as? AutomationError)?.userMessage ?? f.error.localizedDescription
                ctx.set("error", .string(message))
                // The failure is handled, so it doesn't count against the run: shown as skipped, with what went wrong.
                _ = update(ctx.runID) { r in
                    for i in r.steps.indices where r.steps[i].status == .failed && r.steps[i].index.hasPrefix(prefix)
                        && !r.steps[i].index.hasPrefix(prefix + "catch.") {
                        r.steps[i].status = .skipped
                        r.steps[i].message = "Failed, so Try ran its other steps: " + (r.steps[i].message ?? message)
                    }
                }
                try await runSteps(step.nested("catch"), prefix: prefix + "catch.", ctx: ctx, options: options, onError: onError)
            }
        default:
            throw AutomationError.unknownAction(step.action)
        }
    }

    /// Conditions: {"var": "x", "equals": 1}, {"var": "x", "exists": true}, {"action": "ui.exists", …},
    /// {"not": …}, {"all": […]}, {"any": […]}, or a literal / "{{template}}".
    public func evaluate(_ condition: JSONValue, ctx: RunContext) async throws -> Bool {
        switch condition {
        case .object(let o):
            if let n = o["not"] { return try await !evaluate(n, ctx: ctx) }
            if let all = o["all"]?.arrayValue {
                for c in all where try await !evaluate(c, ctx: ctx) { return false }
                return true
            }
            if let any = o["any"]?.arrayValue {
                for c in any where try await evaluate(c, ctx: ctx) { return true }
                return false
            }
            if let name = o["var"]?.stringValue {
                let v = Template.lookup(name, ctx.variables)
                if let e = o["exists"]?.boolValue { return (v != nil && v != .null) == e }
                if let eq = o["equals"] { return compare(v, Template.render(eq, ctx.variables)) == 0 }
                if let ne = o["notEquals"] { return compare(v, Template.render(ne, ctx.variables)) != 0 }
                if let gt = o["greaterThan"] { return (compare(v, gt) ?? 0) > 0 }
                if let lt = o["lessThan"] { return (compare(v, lt) ?? 0) < 0 }
                if let c = o["contains"]?.stringValue { return v?.stringValue?.localizedCaseInsensitiveContains(Template.render(c, ctx.variables)) ?? false }
                return v?.isTruthy ?? false
            }
            if let action = o["action"]?.stringValue {
                guard let h = registry.handler(action) else {
                    guard let spec = ActionCatalog.spec(action) else { throw AutomationError.unknownAction(action) }
                    // A dry run on a machine that can't do the check previews the branch where it's true.
                    if ctx.dryRun { ctx.log("Dry run: \(spec.group) > \(spec.title) can't be checked here, so it's taken as true."); return true }
                    throw AutomationError.unsupportedOnThisPlatform("\(spec.group) > \(spec.title)")
                }
                let step = Step(json: Template.render(condition, ctx.variables))
                return try await h.perform(step, ctx).isTruthy
            }
            return true
        case .string(let s):
            return JSONValue.string(Template.render(s, ctx.variables)).isTruthy
        default:
            return condition.isTruthy
        }
    }

    private func compare(_ a: JSONValue?, _ b: JSONValue) -> Int? {
        guard let a else { return b.isNull ? 0 : nil }
        if let x = a.doubleValue, let y = b.doubleValue, case .number = b { return x == y ? 0 : (x < y ? -1 : 1) }
        if let x = a.doubleValue, let y = b.doubleValue, Double(a.stringValue ?? "") != nil, Double(b.stringValue ?? "") != nil { return x == y ? 0 : (x < y ? -1 : 1) }
        if case .bool(let y) = b, let x = a.boolValue { return x == y ? 0 : 1 }
        let x = a.stringValue ?? a.description, y = b.stringValue ?? b.description
        return x == y ? 0 : (x < y ? -1 : 1)
    }

    static func withTimeout<T: Sendable>(ms: Int, _ op: @escaping @Sendable () async throws -> T) async throws -> T {
        try await withThrowingTaskGroup(of: T.self) { group in
            group.addTask { try await op() }
            group.addTask {
                try await Task.sleep(nanoseconds: UInt64(ms) * 1_000_000)
                throw AutomationError.timedOut(ms: ms - 2000)
            }
            defer { group.cancelAll() }
            guard let first = try await group.next() else { throw AutomationError.timedOut(ms: ms) }
            return first
        }
    }
}

extension RunRecord {
    static func cancelled(_ c: Command, _ id: String) -> RunRecord {
        RunRecord(id: id, commandID: c.id, commandName: c.name, app: c.app, trigger: nil, dryRun: false, startedAt: Date(),
                  finishedAt: Date(), status: .cancelled, steps: [], totalSteps: c.steps.count, failure: nil, messages: ["Cleared by the panic key"])
    }
}

// MARK: Run log storage

/// Run logs as JSON lines, rotated at 50 MB.
public final class RunLogStore: @unchecked Sendable {
    public let directory: URL
    public let maxBytes: Int
    private let lock = NSLock()

    public init(directory: URL, maxBytes: Int = 50 * 1024 * 1024) {
        self.directory = directory
        self.maxBytes = maxBytes
        try? FileManager.default.createDirectory(at: screenshotsURL, withIntermediateDirectories: true)
    }

    public var currentURL: URL { directory.appendingPathComponent("runs.jsonl") }
    public var screenshotsURL: URL { directory.appendingPathComponent("screenshots", isDirectory: true) }

    public func append(_ record: RunRecord) {
        lock.lock(); defer { lock.unlock() }
        guard var line = try? JSONEncoder.iso.encode(record) else { return }
        line.append(0x0A)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        if let size = ((try? FileManager.default.attributesOfItem(atPath: currentURL.path))?[.size] as? NSNumber)?.intValue, size + line.count > maxBytes {
            let stamp = Library.stampFormatter.string(from: Date())
            try? FileManager.default.moveItem(at: currentURL, to: directory.appendingPathComponent("runs-\(stamp).jsonl"))
        }
        if let h = try? FileHandle(forWritingTo: currentURL) {
            h.seekToEndOfFile(); h.write(line); try? h.close()
        } else {
            try? line.write(to: currentURL)
        }
    }

    /// Most recent runs first. Reads only the tail of the current file.
    public func recent(limit: Int = 100) -> [RunRecord] {
        lock.lock(); defer { lock.unlock() }
        guard let h = try? FileHandle(forReadingFrom: currentURL) else { return [] }
        defer { try? h.close() }
        let size = h.seekToEndOfFile()
        let window: UInt64 = 4 * 1024 * 1024
        h.seek(toFileOffset: size > window ? size - window : 0)
        let data = h.readDataToEndOfFile()
        let dec = JSONDecoder.iso
        let lines = data.split(separator: 0x0A)
        return lines.suffix(limit).compactMap { try? dec.decode(RunRecord.self, from: Data($0)) }.reversed()
    }
}

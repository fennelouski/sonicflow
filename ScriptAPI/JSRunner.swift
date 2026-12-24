import Foundation
import Engine
#if canImport(JavaScriptCore)
@preconcurrency import JavaScriptCore

/// Runs .js commands in JavaScriptCore. Each script gets a fresh context; nothing leaks between runs.
/// The script body runs inside an async function, so top-level `await` works.
public final class JSRunner: ScriptRunner, @unchecked Sendable {
    public init() {}

    /// Syntax check for the editor and for lint. Nil when the script parses.
    public static func check(_ source: String) -> String? {
        guard let ctx = JSContext() else { return "JavaScriptCore isn't available." }
        var problem: String?
        ctx.exceptionHandler = { _, e in problem = describe(e) }
        // Function() parses without running.
        ctx.globalObject.setValue(wrap(source), forProperty: "__src")
        ctx.evaluateScript("new Function(__src)")
        return problem
    }

    /// The script inside an async function. Its first line notes where it starts, so `__line()` in the prelude can
    /// turn a stack frame into the script's own line number; the sourceURL names its frames command.js.
    static func wrap(_ source: String) -> String {
        "return (async () => { if (typeof __frameLine === \"function\") __base = __frameLine(new Error().stack);\n\(source)\n})();\n//# sourceURL=command.js"
    }

    /// The script's own line in an error's stack: the first command.js frame, counted from the wrapper's first line.
    static func scriptLine(stack: String?, base: JSValue?) -> Int? {
        guard let base, base.isNumber, let stack else { return nil }
        return ScriptHighlight.scriptLine(stack: stack, base: Int(base.toInt32()))
    }

    /// A script line number passed from the prelude, or nil when it's missing or 0.
    static func line(_ v: JSValue?) -> Int? {
        guard let v, v.isNumber else { return nil }
        let n = Int(v.toInt32())
        return n > 0 ? n : nil
    }

    static func describe(_ e: JSValue?) -> String {
        guard let e else { return "Script error" }
        // Scripts often throw plain text, which has no message of its own.
        let held = e.isObject ? e.objectForKeyedSubscript("message") : nil
        let msg = held.flatMap { $0.isUndefined || $0.isNull ? nil : $0.toString() } ?? e.toString() ?? "Script error"
        if e.isObject, let line = e.objectForKeyedSubscript("line")?.toInt32(), line > 1 { return "\(msg) (line \(line - 1))" }
        return msg
    }

    public func run(source: String, ctx: RunContext) async throws {
        let session = Session(ctx: ctx)
        try await session.run(source)
    }

    /// One script run. All JavaScriptCore work happens on `queue`.
    final class Session: @unchecked Sendable {
        let ctx: RunContext
        let queue = DispatchQueue(label: "script")
        var js: JSContext!
        var lastError: Error?
        var lastErrorMessage: String?
        var cont: CheckedContinuation<Void, Error>?
        var tasks: [Task<Void, Never>] = []
        /// The step a synchronous call is waiting on. Cancelled directly, since the script queue is blocked meanwhile.
        let syncTask = Locked<Task<Void, Never>?>(nil)
        /// Set as soon as the run is stopped. A script that catches the error and carries on gets no more steps.
        let stopped = Locked(false)

        /// Resumes once, on `queue`.
        func finish(_ result: Result<Void, Error>) {
            guard let c = cont else { return }
            cont = nil
            tasks.forEach { $0.cancel() }
            tasks = []
            c.resume(with: stopped.get() ? .failure(AutomationError.stoppedByPanic) : result)
        }

        init(ctx: RunContext) { self.ctx = ctx }

        func run(_ source: String) async throws {
            try await withTaskCancellationHandler {
                try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
                    queue.async {
                        self.cont = cont
                        self.start(source)
                    }
                }
            } onCancel: {
                self.stopped.set(true)
                self.syncTask.get()?.cancel()
                self.queue.async { self.finish(.failure(AutomationError.stoppedByPanic)) }
            }
        }

        private func start(_ source: String) {
            guard let js = JSContext() else { finish(.failure(AutomationError.unsupportedOnThisPlatform("Scripts"))); return }
            self.js = js
            js.name = ctx.command.name
            var syntaxError: String?
            js.exceptionHandler = { _, e in syntaxError = JSRunner.describe(e) }
            install(js)
            js.evaluateScript(ScriptPrelude.source)
            if let s = syntaxError { finish(.failure(AutomationError.actionFailed("The script API failed to load: \(s)"))); return }

            // Command inputs and variables are available as `input`.
            if let data = try? JSONValue.encode(.object(ctx.variables), pretty: false), let text = String(data: data, encoding: .utf8) {
                js.evaluateScript("var input = \(text);")
            }
            js.evaluateScript(SoundFlowCompat.source)
            if let s = syntaxError { finish(.failure(AutomationError.actionFailed("The SoundFlow script layer failed to load: \(s)"))); return }
            js.globalObject.setValue(JSRunner.wrap(source), forProperty: "__src")
            guard let promise = js.evaluateScript("(new Function(__src))()"), syntaxError == nil, !promise.isUndefined else {
                finish(.failure(AutomationError.actionFailed("The script has an error: \(syntaxError ?? "it didn't start").")))
                return
            }
            let onDone: @convention(block) (JSValue?) -> Void = { [self] _ in finish(.success(())) }
            let onFail: @convention(block) (JSValue?) -> Void = { [self] reason in
                // SoundFlow scripts stop quietly with `throw 0`.
                if let r = reason, r.isNumber, r.toInt32() == 0 { ctx.log("The script stopped itself."); finish(.success(())); return }
                var message = JSRunner.describe(reason)
                // An action failure keeps its step number and plain message.
                if let e = lastError, message.hasPrefix(lastErrorMessage ?? "\u{0}") { finish(.failure(e)); return }
                // Other errors name the script's own line, read from the stack as the prelude's __line() does.
                if ScriptHighlight.syntaxErrorLine(message) == nil,
                   let line = JSRunner.scriptLine(stack: reason?.objectForKeyedSubscript("stack")?.toString(),
                                                  base: js.objectForKeyedSubscript("__base")) {
                    message += " (line \(line))"
                }
                finish(.failure(AutomationError.actionFailed("Script error: \(message)")))
            }
            promise.invokeMethod("then", withArguments: [unsafeBitCast(onDone, to: AnyObject.self), unsafeBitCast(onFail, to: AnyObject.self)])
        }

        private func install(_ js: JSContext) {
            let ctx = self.ctx
            let native: @convention(block) (String, String, JSValue?) -> JSValue = { [weak self] action, paramsJSON, lineValue in
                guard let self, let js = JSContext.current() else { return JSValue(undefinedIn: JSContext.current()) }
                return JSValue(newPromiseIn: js) { resolve, reject in
                    guard !self.stopped.get() else {
                        reject?.call(withArguments: [JSValue(newErrorFromMessage: "The script stopped.", in: js) as Any])
                        return
                    }
                    let params = (try? JSONValue.decode(paramsJSON))?.objectValue ?? [:]
                    var json = params
                    json["action"] = .string(action)
                    let step = Step(json: .object(json))
                    let line = JSRunner.line(lineValue)
                    let queue = self.queue
                    let task = Task {
                        do {
                            let result = try await ctx.engine.runScriptStep(step, line: line, ctx: ctx)
                            let text = (try? JSONValue.encode(result, pretty: false)).flatMap { String(data: $0, encoding: .utf8) } ?? "null"
                            queue.async { resolve?.call(withArguments: [text]) }
                        } catch {
                            let message = Engine.message(for: error)
                            queue.async {
                                self.lastError = error
                                self.lastErrorMessage = message
                                reject?.call(withArguments: [JSValue(newErrorFromMessage: message, in: js) as Any])
                            }
                        }
                    }
                    self.tasks.append(task)
                }
            }
            let nativeSync: @convention(block) (String, String, JSValue?) -> String = { [weak self] action, paramsJSON, lineValue in
                guard let self, !self.stopped.get() else { return #"{"ok":false,"error":"The script stopped."}"# }
                var json = (try? JSONValue.decode(paramsJSON))?.objectValue ?? [:]
                json["action"] = .string(action)
                let step = Step(json: .object(json))
                let line = JSRunner.line(lineValue)
                let done = DispatchSemaphore(value: 0)
                let box = SyncResult()
                // Scripts run on their own queue, so waiting here doesn't hold up the engine.
                let task = Task {
                    do { box.set(.success(try await ctx.engine.runScriptStep(step, line: line, ctx: ctx))) } catch { box.set(.failure(error)) }
                    done.signal()
                }
                self.syncTask.set(task)
                if self.stopped.get() { task.cancel() }  // Stopped between the check above and here.
                done.wait()
                self.syncTask.set(nil)
                let reply: JSONValue
                switch box.get() {
                case .success(let v)?: reply = .object(["ok": .bool(true), "value": v])
                case .failure(let error)?:
                    let message = Engine.message(for: error)
                    self.lastError = error
                    self.lastErrorMessage = message
                    reply = .object(["ok": .bool(false), "error": .string(message)])
                case nil: reply = .object(["ok": .bool(false), "error": .string("The script stopped.")])
                }
                return (try? JSONValue.encode(reply, pretty: false)).flatMap { String(data: $0, encoding: .utf8) } ?? #"{"ok":false,"error":"?"}"#
            }
            let getState: @convention(block) (String) -> String = { key in
                guard let v = ctx.engine.state[key], let d = try? JSONValue.encode(v, pretty: false) else { return "" }
                return String(data: d, encoding: .utf8) ?? ""
            }
            let setState: @convention(block) (String, String) -> Void = { key, value in
                ctx.engine.setState(key, (try? JSONValue.decode(value)) ?? .null)
            }
            let isStopped: @convention(block) () -> Bool = { [weak self] in self?.stopped.get() ?? true }
            js.setObject(isStopped, forKeyedSubscript: "__stopped" as NSString)
            js.setObject(nativeSync, forKeyedSubscript: "__nativeSync" as NSString)
            js.setObject(getState, forKeyedSubscript: "__getState" as NSString)
            js.setObject(setState, forKeyedSubscript: "__setState" as NSString)
            let log: @convention(block) (String, String, JSValue?) -> Void = { level, message, lineValue in
                ctx.log(level == "info" ? message : "\(level): \(message)", line: JSRunner.line(lineValue))
            }
            let getVar: @convention(block) (String) -> String = { key in
                guard let v = ctx.variables[key], let d = try? JSONValue.encode(v, pretty: false) else { return "" }
                return String(data: d, encoding: .utf8) ?? ""
            }
            let setVar: @convention(block) (String, String) -> Void = { key, value in
                ctx.set(key, (try? JSONValue.decode(value)) ?? .null)
            }
            js.setObject(native, forKeyedSubscript: "__native" as NSString)
            js.setObject(log, forKeyedSubscript: "__log" as NSString)
            js.setObject(getVar, forKeyedSubscript: "__getVar" as NSString)
            js.setObject(setVar, forKeyedSubscript: "__setVar" as NSString)
        }
    }
}
/// A value shared between the script queue and a step's task.
final class Locked<T>: @unchecked Sendable {
    private var value: T
    private let lock = NSLock()
    init(_ value: T) { self.value = value }
    func get() -> T { lock.lock(); defer { lock.unlock() }; return value }
    func set(_ v: T) { lock.lock(); value = v; lock.unlock() }
}

final class SyncResult: @unchecked Sendable {
    private let inner = Locked<Result<JSONValue, Error>?>(nil)
    func set(_ r: Result<JSONValue, Error>) { inner.set(r) }
    func get() -> Result<JSONValue, Error>? { inner.get() }
}
#endif

import Foundation
import Engine
#if canImport(JavaScriptCore)
import JavaScriptCore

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

    static func wrap(_ source: String) -> String {
        "return (async () => {\n\(source)\n})();"
    }

    static func describe(_ e: JSValue?) -> String {
        guard let e else { return "Script error" }
        let msg = e.objectForKeyedSubscript("message")?.toString() ?? e.toString() ?? "Script error"
        if let line = e.objectForKeyedSubscript("line")?.toInt32(), line > 1 { return "\(msg) (line \(line - 1))" }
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

        /// Resumes once, on `queue`.
        func finish(_ result: Result<Void, Error>) {
            guard let c = cont else { return }
            cont = nil
            tasks.forEach { $0.cancel() }
            tasks = []
            c.resume(with: result)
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
            js.globalObject.setValue(JSRunner.wrap(source), forProperty: "__src")
            guard let promise = js.evaluateScript("(new Function(__src))()"), syntaxError == nil, !promise.isUndefined else {
                finish(.failure(AutomationError.actionFailed("The script has an error: \(syntaxError ?? "it didn't start").")))
                return
            }
            let onDone: @convention(block) (JSValue?) -> Void = { [self] _ in finish(.success(())) }
            let onFail: @convention(block) (JSValue?) -> Void = { [self] reason in
                let message = JSRunner.describe(reason)
                // An action failure keeps its step number and plain message.
                if let e = lastError, message.hasPrefix(lastErrorMessage ?? "\u{0}") { finish(.failure(e)); return }
                finish(.failure(AutomationError.actionFailed("Script error: \(message)")))
            }
            promise.invokeMethod("then", withArguments: [unsafeBitCast(onDone, to: AnyObject.self), unsafeBitCast(onFail, to: AnyObject.self)])
        }

        private func install(_ js: JSContext) {
            let ctx = self.ctx
            let native: @convention(block) (String, String) -> JSValue = { [weak self] action, paramsJSON in
                guard let self, let js = JSContext.current() else { return JSValue(undefinedIn: JSContext.current()) }
                return JSValue(newPromiseIn: js) { resolve, reject in
                    let params = (try? JSONValue.decode(paramsJSON))?.objectValue ?? [:]
                    var json = params
                    json["action"] = .string(action)
                    let step = Step(json: .object(json))
                    let queue = self.queue
                    let task = Task {
                        do {
                            let result = try await ctx.engine.runScriptStep(step, ctx: ctx)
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
            let log: @convention(block) (String, String) -> Void = { level, message in
                ctx.log(level == "info" ? message : "\(level): \(message)")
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
#endif

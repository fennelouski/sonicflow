import Foundation
import Engine

/// What the Logic bounce queue needs from Logic. Mac/LogicWindows.swift does it through Accessibility; tests stand in for it.
protocol LogicControl: Sendable {
    func screen() async throws -> LogicScreen
    func open(_ project: String) async throws
    /// Closes a menu that was left open. Logic does nothing else while one is.
    func dismissMenu() async throws
    func choose(_ menu: [String]) async throws
    /// Presses a button in a panel, if that panel is still the one on top.
    func press(_ button: String, in panel: LogicScreen.Panel) async throws
    /// Opens the save window's Go to Folder sheet, fills it in, or goes there.
    func showGoTo() async throws
    func fillGoTo(_ folder: String) async throws
    func acceptGoTo() async throws
    func closeGoTo() async throws
    func setFileName(_ name: String) async throws
    /// Notes the folder Logic's save window opens on, and puts it back.
    func rememberFolder()
    func putBackFolder()
}

/// Prints a BounceQueue through Logic Pro's own windows, since Logic has no scripting interface: opens each project, bounces
/// with the settings its Bounce window has, looks for the file and closes the project without saving.
///
/// It only ever closes, or answers for, the one project it opened, which it knows by its file. A question it doesn't know is
/// cancelled and the project counts as failed. When it can't tell what Logic is doing, it stops and leaves Logic as it is.
struct LogicBounceRunner<Control: LogicControl> {
    var logic: Control
    var tickMs = 250
    var openTimeoutMs = 300_000
    var windowTimeoutMs = 15_000
    /// How long Logic may show nothing at all after it's asked to open a project before a menu is taken to be in the way.
    var nothingMs = 30_000
    var bounceTimeoutMs = 4 * 3_600_000
    /// How long nothing may be on screen before a missing file counts as missing.
    var settleMs = 5_000
    /// How long Logic has to show no window before a project counts as open, or a bounce as finished.
    var steadyMs = 1_500
    var progress: @Sendable (String) -> Void = { _ in }
    var log: @Sendable (String) -> Void = { _ in }

    static var bounceMenu: [String] { ["File", "Bounce", "Project or Section..."] }
    static var closeMenu: [String] { ["File", "Close Project"] }

    /// This project can't be printed, and the queue can go on once Logic is tidy again.
    struct Skip: Error { var message: String }
    /// What Logic shows isn't something the queue can go on from.
    struct Stop: Error { var message: String }

    func run(_ queue: BounceQueue) async throws -> BounceQueueRunner.Result {
        #if os(macOS)
        let awake = ProcessInfo.processInfo.beginActivity(options: [.userInitiated, .idleSystemSleepDisabled], reason: "Bouncing in Logic")
        defer { ProcessInfo.processInfo.endActivity(awake) }
        #endif
        if let why = Self.busy(try await logic.screen()) { throw AutomationError.actionFailed(why) }
        logic.rememberFolder()
        defer { logic.putBackFolder() }
        var outcomes = Array(repeating: BounceQueue.Outcome.notStarted, count: queue.items.count)
        progress(BounceQueue.progress(outcomes, total: outcomes.count))
        for (i, item) in queue.items.enumerated() {
            do {
                try checkCancelled()
                do {
                    try await bounce(item)
                    outcomes[i] = .printed
                } catch let s as Skip { outcomes[i] = .failed(s.message) }
                try await tidy(item.session)
            } catch {
                if BounceQueueRunner.isCancel(error) {
                    log("Stopped during \(item.fileName), with \(BounceQueue.progress(outcomes, total: outcomes.count)) done. Logic was left as it was: a bounce that's running goes on, and \(item.sessionName) can still be open.")
                    throw AutomationError.stoppedByPanic
                }
                let why = (error as? Stop)?.message ?? BounceQueueRunner.words(error)
                if outcomes[i] == .notStarted { outcomes[i] = .failed(why) }
                progress(BounceQueue.progress(outcomes, total: outcomes.count))
                return .init(outcomes: outcomes, stopped: "Stopped at \(item.sessionName). \(why) Logic was left as it was.")
            }
            progress(BounceQueue.progress(outcomes, total: outcomes.count))
        }
        return .init(outcomes: outcomes, stopped: nil)
    }

    /// Why the queue can't start with what Logic shows, or nil.
    static func busy(_ s: LogicScreen) -> String? {
        if !s.projects.isEmpty {
            let names = BounceQueue.list(s.projects.map(shown))
            return "\(names) \(s.projects.count == 1 ? "is" : "are") open in Logic. Save and close \(s.projects.count == 1 ? "it" : "them") first: the queue only starts with no project open."
        }
        return s.panel.map { "Logic is showing a window: \($0.words). Answer or close it first." }
    }
    static func shown(_ project: String) -> String { project.hasPrefix("/") ? BounceQueue.name(ofSession: project) : project }

    // MARK: One project

    func bounce(_ item: BounceQueue.Item) async throws {
        let path = item.session, name = item.sessionName
        guard FileManager.default.fileExists(atPath: path) else { throw Skip(message: "The project isn't there any more.") }
        // Looked at again here: hours may have passed since the plan.
        guard !LogicProject.hasAutosave(path) else { throw Skip(message: "Logic has an autosaved version of it. Open and save it first.") }
        guard files(item).isEmpty else { throw Skip(message: "A file with that name is there already.") }
        if let why = Self.busy(try await logic.screen()) { throw Stop(message: why) }

        try await logic.open(path)
        try await waitUntilOpen(path, name)

        try await logic.choose(Self.bounceMenu)
        let window = try await waitFor(.bounce, project: path, "Logic's Bounce window didn't open.")
        // These settings are Logic's, not the project's, so the next project would meet the same.
        guard !window.checked.contains(where: { $0.hasPrefix("Burn") }) else {
            try await cancel(window); throw Stop(message: "Logic's Bounce window is set to burn a disc. Turn that off there and start again.")
        }
        guard window.checked.contains(where: { name in ["Uncompressed", "MP3", "M4A"].contains { name.hasPrefix($0) } }) else {
            try await cancel(window); throw Stop(message: "Logic's Bounce window has no file format turned on. Choose one there and start again.")
        }
        try await logic.press("OK", in: window)
        _ = try await waitFor(.save, project: path, "Logic's save window didn't open.")

        do { try FileManager.default.createDirectory(atPath: item.folder, withIntermediateDirectories: true) }
        catch { throw Skip(message: "The folder \(item.folder) couldn't be made. \(error.localizedDescription)") }
        let save = try await aim(at: item)
        guard files(item).isEmpty else { throw Skip(message: "A file with that name is there already.") }
        try await logic.press("Bounce", in: save)
        try await waitForFile(item, path)
    }

    func waitUntilOpen(_ path: String, _ name: String) async throws {
        var steady: Date?, missing: String?, dismissed = false
        let asked = Date()
        let opened = try await wait(openTimeoutMs) { s -> Bool? in
            try onlyOurs(s, path)
            if let p = s.panel {
                steady = nil
                switch LogicScreen.kind(p) {
                case .progress: return nil
                case .autosave: throw Stop(message: "Logic asks which version of \(name) to open, and can't be told neither. Choose one in Logic.")
                case .missingFile where missing == nil:
                    // It has no Cancel. Skipping lets the project open, so it can be closed: it isn't bounced without its audio.
                    missing = "Audio is missing: “\(LogicScreen.quoted(p) ?? "a file")” isn't where the project expects it. Open the project and find it first."
                    try await logic.press("Skip All", in: p)
                    guard try await wait(windowTimeoutMs, { $0.panel?.isSame(as: p) == true ? nil : true }) != nil else { throw Stop(message: "Logic kept asking for missing audio.") }
                    return nil
                default: throw Skip(message: "Logic asked: \(p.words)")
                }
            }
            guard !s.projects.isEmpty else {
                if !dismissed, missing == nil, Date().timeIntervalSince(asked) * 1000 >= Double(nothingMs) {
                    dismissed = true
                    try await logic.dismissMenu()
                }
                return nil
            }
            let since = steady ?? Date()
            steady = since
            return Date().timeIntervalSince(since) * 1000 >= Double(steadyMs) ? true : nil
        }
        if opened != nil, let missing { throw Skip(message: missing) }
        guard opened != nil else { throw Stop(message: "\(name) didn't open in \(openTimeoutMs / 60_000) minutes.") }
    }

    /// Sets the save window's folder and name, and only gives the window back once it shows both.
    func aim(at item: BounceQueue.Item) async throws -> LogicScreen.Panel {
        let folder = item.folder, short = (folder as NSString).lastPathComponent, path = item.session
        let lost = "Logic's save window didn't go to \(folder)."
        try await logic.showGoTo()
        _ = try await waitFor(.goTo, project: nil, path: path, lost)
        try await logic.fillGoTo(folder)
        // The sheet offers the folder it found. Return goes to that one, which can be another with a name like it.
        let found = try await wait(windowTimeoutMs) { s -> Bool? in
            try onlyOurs(s, path)
            guard let p = s.panel, let typed = p.goTo, let f = p.goToFound else { return nil }
            return LogicProject.same(typed, folder) && LogicProject.same(f, folder) ? true : nil
        }
        guard found != nil else { throw Skip(message: lost) }
        try await logic.acceptGoTo()
        guard try await wait(windowTimeoutMs, { s in s.kind == .save && s.panel?.folder == short ? true : nil }) != nil else { throw Skip(message: lost) }
        try await logic.setFileName(item.fileName)
        let ready = try await wait(windowTimeoutMs) { s -> LogicScreen.Panel? in
            try onlyOurs(s, path)
            guard let p = s.panel, s.kind == .save, p.folder == short, p.fileName == item.fileName, LogicScreen.names(p, project: path) else { return nil }
            return p
        }
        guard let ready else { throw Skip(message: "Logic's save window didn't take the name \(item.fileName).") }
        return ready
    }

    /// Logic shows a progress window while it bounces and nothing when it's done, so the end is: no window, and a file that
    /// has stopped growing.
    func waitForFile(_ item: BounceQueue.Item, _ path: String) async throws {
        var quiet: Date?, last: [String: Int] = [:]
        let started = Date()
        let done = try await wait(bounceTimeoutMs) { s -> Bool? in
            try onlyOurs(s, path)
            if let p = s.panel {
                quiet = nil
                switch LogicScreen.kind(p) {
                case .progress: return nil
                case .save where Date().timeIntervalSince(started) * 1000 < Double(windowTimeoutMs): return nil
                case .fileExists: throw Skip(message: "A file with that name is there already.")
                default: throw Skip(message: "Logic asked: \(p.words)")
                }
            }
            let now = files(item)
            defer { last = now }
            let since = quiet ?? Date()
            quiet = since
            // Not at once: the file is there before the progress window is.
            if !now.isEmpty, now == last, now.values.allSatisfy({ $0 > 0 }), Date().timeIntervalSince(since) * 1000 >= Double(steadyMs) { return true }
            guard Date().timeIntervalSince(since) * 1000 < Double(settleMs) || (!now.isEmpty && now != last) else {
                throw Skip(message: "Logic finished, but the file isn't in \(item.folder).")
            }
            return nil
        }
        guard done != nil else { throw Stop(message: "The bounce took longer than \(bounceTimeoutMs / 3_600_000) hours.") }
    }

    /// The sound files with a bounce's name, and their sizes.
    func files(_ item: BounceQueue.Item) -> [String: Int] {
        let wanted = Set(BounceQueue.App.logic.soundFiles.map { (item.fileName + "." + $0).lowercased() })
        var out: [String: Int] = [:]
        for f in (try? FileManager.default.contentsOfDirectory(atPath: item.folder)) ?? [] where wanted.contains(f.lowercased()) {
            out[f] = ((try? FileManager.default.attributesOfItem(atPath: (item.folder as NSString).appendingPathComponent(f)))?[.size] as? NSNumber)?.intValue ?? 0
        }
        return out
    }

    // MARK: Back to nothing open

    /// Cancels what's still being asked and closes the project the queue opened, without saving.
    func tidy(_ path: String) async throws {
        for _ in 0..<8 {
            let s = try await logic.screen()
            try onlyOurs(s, path)
            if let p = s.panel { try await cancel(p); continue }
            guard !s.projects.isEmpty else {
                // A project whose question was cancelled can still turn up.
                let late = try await wait(steadyMs) { s in s == LogicScreen() ? nil : true }
                if late == nil { return }
                continue
            }
            try await logic.choose(Self.closeMenu)
            var answered = false
            let closed = try await wait(openTimeoutMs) { s -> Bool? in
                try onlyOurs(s, path)
                guard let p = s.panel else { return s.projects.isEmpty ? true : nil }
                switch LogicScreen.kind(p) {
                case .progress: return nil
                case .saveChanges:
                    if answered { return nil }
                    // The one answer that can lose work, so it's only given with nothing but the queue's own project open, by name.
                    guard s.projects.count == 1, LogicScreen.names(p, project: path) else { throw Stop(message: "Logic asked about something else: \(p.words)") }
                    try await logic.press("Don't Save", in: p)
                    answered = true
                    return nil
                default: throw Stop(message: "Logic asked: \(p.words)")
                }
            }
            guard closed != nil else { throw Stop(message: "The project didn't close.") }
            return
        }
        throw Stop(message: "Logic kept asking something.")
    }

    func cancel(_ p: LogicScreen.Panel) async throws {
        let kind = LogicScreen.kind(p)
        let closed = { (s: LogicScreen) -> Bool? in s.panel?.isSame(as: p) == true ? nil : true }
        if kind == .goTo {
            // It takes no notice while it's still sliding open.
            for _ in 0..<3 {
                try await logic.closeGoTo()
                if try await wait(1_500, closed) != nil { return }
            }
            throw Stop(message: "Logic's Go to Folder sheet didn't close.")
        }
        guard kind != .progress, let button = p.buttons.first(where: { $0 == "Cancel" }) else {
            throw Stop(message: kind == .progress ? "Logic is still busy: \(p.words)" : "Logic asked something without a Cancel button: \(p.words)")
        }
        try await logic.press(button, in: p)
        guard try await wait(windowTimeoutMs, closed) != nil else { throw Stop(message: "Cancel didn't close a window: \(p.words)") }
    }

    /// Someone may have opened a project meanwhile. Nothing is pressed from then on.
    func onlyOurs(_ s: LogicScreen, _ path: String) throws {
        if let other = s.projects.first(where: { !LogicProject.same($0, path) }) { throw Stop(message: "Another project is open: \(Self.shown(other)).") }
    }

    // MARK: Waiting

    func waitFor(_ kind: LogicScreen.Kind, project: String?, path: String? = nil, _ otherwise: String) async throws -> LogicScreen.Panel {
        let ours = project ?? path ?? ""
        let p = try await wait(windowTimeoutMs) { s -> LogicScreen.Panel? in
            try onlyOurs(s, ours)
            guard let p = s.panel else { return nil }
            let now = LogicScreen.kind(p)
            if now == kind {
                guard project == nil || LogicScreen.names(p, project: ours) else { throw Skip(message: "Logic showed a window for something else: \(p.words)") }
                return p
            }
            // The window before this one can take a moment to go.
            if [.bounce, .save, .progress].contains(now) { return nil }
            throw Skip(message: "Logic asked: \(p.words)")
        }
        guard let p else { throw Skip(message: otherwise) }
        return p
    }

    func wait<T>(_ ms: Int, _ check: (LogicScreen) async throws -> T?) async throws -> T? {
        let deadline = Date().addingTimeInterval(Double(ms) / 1000)
        while true {
            try checkCancelled()
            if let v = try await check(try await logic.screen()) { return v }
            guard Date() < deadline else { return nil }
            try await Task.sleep(nanoseconds: UInt64(tickMs) * 1_000_000)
        }
    }

    func checkCancelled() throws { if Task.isCancelled { throw AutomationError.stoppedByPanic } }
}

enum LogicBounceQueue {
    static func register(_ r: ActionRegistry) {
        r.register("logic.bouncePlan") { step, ctx in
            let found = try BounceQueueRunner.find(step["projects"], which: step["which"], skipLabel: step["skipLabel"], app: .logic)
            let autosaved = found.sessions.filter(LogicProject.hasAutosave), ready = found.sessions.filter { !autosaved.contains($0) }
            guard !ready.isEmpty else {
                throw AutomationError.actionFailed("Nothing to print. Logic has an autosaved version of \(BounceQueue.list(autosaved.map(BounceQueue.name(ofSession:)))) and asks which to open. Open and save \(autosaved.count == 1 ? "it" : "each") first.")
            }
            var open: String?
            #if os(macOS)
            // Said before anyone says yes and walks away. The queue itself looks again.
            if !ctx.dryRun, let windows = try? LogicWindows(ctx: ctx), let s = try? await windows.screen(), !s.projects.isEmpty {
                open = BounceQueue.list(s.projects.map(LogicBounceRunner<LogicWindows>.shown))
            }
            #endif
            let queue = BounceQueue.plan(logicProjects: ready) { FileManager.default.fileExists(atPath: $0) }
            return BounceQueueRunner.planned(queue, summary: queue.summary(openSession: open, skipped: found.older, labelled: found.labelled, label: found.label,
                                                                          autosaved: autosaved.map(BounceQueue.name(ofSession:))), ctx: ctx)
        }
        #if os(macOS)
        r.register("logic.bounceQueue") { step, ctx in
            guard let queue = BounceQueue(json: step["plan"]), !queue.items.isEmpty, queue.app == .logic else {
                throw AutomationError.invalidStep("Give it a plan from Plan Logic bounces, such as {{plan}}.")
            }
            let engine = ctx.engine
            var runner = LogicBounceRunner(logic: try LogicWindows(ctx: ctx, launch: true))
            runner.log = { ctx.log($0) }
            runner.progress = { engine.setState("bounce.progress", .string($0)) }
            return try BounceQueueRunner.finished(queue, try await runner.run(queue), ctx: ctx)
        }
        #endif
    }
}

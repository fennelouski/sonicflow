import Foundation
import Engine
import Actions
import Server
import Themes
import Triggers

/// Wires the library, engine, themes and surface server together.
/// The Mac app and the CLI both build one of these, so they behave the same.
public final class Workspace: @unchecked Sendable {
    public let library: Library
    public let engine: Engine
    public let registry: ActionRegistry
    public let themes: ThemeStore
    public let runLog: RunLogStore
    public let pairing: PairingStore
    public private(set) var server: SurfaceServer?
    private var listener: SocketListener?
    /// Every input source feeds this. Its triggers come from the library's triggers.json.
    public private(set) var router: TriggerRouter!
    private var osc: OSCListener?
    /// Listeners for packs' OSC feedback, by port.
    private var feedbackListeners: [UInt16: OSCListener] = [:]
    /// Checks waiting for a reply, by id: the reply address and what to call.
    private var replyWaiters: [UUID: (pattern: String, call: @Sendable () -> Void)] = [:]
    private var feedbackBind: String?
    /// Schedules and file arrivals. Started by the app and by `sonicflow-cli serve`.
    public private(set) var events: EventSources!

    /// Theme shown on phone and tablet surfaces.
    public var surfaceThemeID: String = ThemeStore.defaultTheme.id
    /// Room name shown at the top of the surface, such as "Room A".
    public var roomName: String?
    /// Keys sent for the surface transport bar. Defaults match Pro Tools.
    public var transportKeys: [String: String] = ["play": "space", "stop": "space", "rtz": "return", "record": "cmd+space"]

    /// Reads ticked menu items that packs declare (Loop Playback and the like) into state keys for keys to show.
    public let stateWatcher = StateWatcher()
    /// The app in front, by bundle ID. Set by the Mac app; nil means state watches don't run.
    public var frontmostApp: (@Sendable () -> String?)?
    private var _workingApp: String?
    /// The last app in front that has decks, by bundle ID: phones show its decks first. Set by the Mac app, or by
    /// `sonicflow-cli serve --app`.
    public var workingApp: String? {
        get { lock.lock(); defer { lock.unlock() }; return _workingApp }
        set { lock.lock(); _workingApp = newValue; lock.unlock() }
    }
    private var watchTask: Task<Void, Never>?

    private let lock = NSLock()
    /// Where a surface run came from, merged into its runFinished event so the phone can flash that key.
    private var recentRuns: [String: [String: JSONValue]] = [:]

    public init(root: URL, host: AutomationHost, registerPlatformActions: (ActionRegistry) -> Void = { _ in }) throws {
        library = Library(root: root)
        try library.ensureLayout()
        library.reload()
        registry = ActionRegistry()
        PortableActions.register(registry)
        registerPlatformActions(registry)
        themes = ThemeStore(userDirectory: library.personalURL.appendingPathComponent("themes", isDirectory: true))
        themes.reload()
        runLog = RunLogStore(directory: library.logsURL)
        pairing = PairingStore(url: library.root.appendingPathComponent("devices.json"))
        let lib = library
        let libLock = lock
        engine = Engine(registry: registry, host: host, resolve: { id in libLock.lock(); defer { libLock.unlock() }; return lib.command(id) })
        engine.logStore = runLog
        engine.needsReview = { cmd in libLock.lock(); defer { libLock.unlock() }; return lib.needsReview(cmd) }
        engine.labelFixes = { libLock.lock(); defer { libLock.unlock() }; return lib.fixes }
        router = TriggerRouter(fireWithInputs: { [weak self] trigger, event, extra in
            let inputs = Self.variables(for: event).merging(extra) { _, b in b }
            // An encoder turned left runs its left command, if it has one.
            let left = (extra["dialDelta"]?.doubleValue ?? 0) < 0 ? trigger.leftCommandID : nil
            self?.run(commandID: left ?? trigger.commandID, trigger: Self.describe(event), inputs: inputs)
        })
        router.triggers = library.triggers
        events = EventSources(router: router)
        let previous = engine.onEvent
        engine.onEvent = { [weak self] event in
            previous?(event)
            self?.handle(event)
        }
        stateWatcher.set(stateWatches)
    }

    /// Extra listeners, such as the app's run log view.
    public var onEngineEvent: (@Sendable (EngineEvent) -> Void)?

    public func reload() {
        lock.lock(); library.reload(); lock.unlock()
        stateWatcher.set(stateWatches)
        // A pack added or removed may change which ports to listen on.
        if let bind = feedbackBind, Set(oscFeedback.map(\.port)) != Set(feedbackListeners.keys.map(Int.init)) { startOSCFeedback(bindAddress: bind) }
        router.triggers = library.triggers
        themes.reload()
        server?.broadcastSnapshot()
    }

    // MARK: Show deck on phones

    /// Shows a deck, or a designed surface, on every connected phone or the one with this name.
    /// The Mac app adds Stream Decks; `sonicflow-cli serve` has only phones.
    public func showOnPhones(_ ref: String, device: String?) throws -> String {
        let (id, name): (String, String)
        if let deck = library.findDeck(ref) { (id, name) = (deck.id, deck.name) }
        else if let surface = library.findSurface(ref) { (id, name) = ("surface:" + surface.id, surface.name) }
        else { throw AutomationError.invalidStep("There's no deck or surface called \"\(ref)\".") }
        var names: [String: String] = [:]
        for phone in server?.connectedDevices ?? [] { names["phone:" + phone.id] = phone.name }
        if names.isEmpty { return "No phone is connected, so \(name) wasn't shown." }
        let ids: [String]
        do { ids = try StreamDeckSetup.devices(named: device, in: names) }
        catch let e as StreamDeckChoiceError { throw AutomationError.invalidStep(e.description.replacingOccurrences(of: "No Stream Deck called", with: "No phone called")) }
        server?.send(event: ["type": "showDeck", "deckID": .string(id)], toDeviceIDs: Set(ids.map { String($0.dropFirst(6)) }))
        return "Showed \(name) on " + Set(ids.compactMap { names[$0] }).sorted().joined(separator: ", ")
    }

    // MARK: State watches

    /// Every installed pack's state watches. The first pack to claim a key keeps it.
    public var stateWatches: [StateWatch] {
        lock.lock(); defer { lock.unlock() }
        var seen = Set<String>()
        return library.packs.values.sorted { $0.manifest.id < $1.manifest.id }
            .flatMap { $0.manifest.stateWatches ?? [] }.filter { seen.insert($0.key).inserted }
    }

    private var _shownDeckIDs: Set<String> = []
    /// The decks on Stream Decks now. Set by the Mac app, so state only a deck uses is read only while it's on show.
    public var shownDeckIDs: Set<String> {
        get { lock.lock(); defer { lock.unlock() }; return _shownDeckIDs }
        set { lock.lock(); _shownDeckIDs = newValue; lock.unlock() }
    }

    /// Whether a deck on a Stream Deck lists this state key, or a connected phone could be showing one that does.
    func isShown(stateKey: String) -> Bool {
        let shown = shownDeckIDs
        let phones = !(server?.connectedDevices ?? []).isEmpty
        lock.lock(); defer { lock.unlock() }
        return library.decks.values.contains { $0.value.list?.stateKey == stateKey && (phones || shown.contains($0.value.id)) }
            || (phones && library.surfaces.values.contains { $0.value.items.contains { $0.list?.stateKey == stateKey } })
    }

    /// Polls the watches for the app in front, about once a second, until stopped.
    public func startStateWatches(interval: TimeInterval = 1) {
        stateWatcher.set(stateWatches)
        stateWatcher.isShown = { [weak self] key in self?.isShown(stateKey: key) ?? false }
        watchTask?.cancel()
        watchTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                await self.stateWatcher.poll(frontmostApp: self.frontmostApp?(), engine: self.engine)
                try? await Task.sleep(nanoseconds: UInt64(interval * 1_000_000_000))
            }
        }
    }

    public func stopStateWatches() { watchTask?.cancel(); watchTask = nil }

    // MARK: Running

    @discardableResult
    public func run(commandID: String, trigger: String, dryRun: Bool = false, inputs: [String: JSONValue] = [:]) -> Task<RunRecord, Never> {
        let engine = self.engine
        return Task { await engine.run(commandID: commandID, options: RunOptions(dryRun: dryRun, inputs: inputs, trigger: trigger)) }
    }

    /// Variables an event hands to the command it runs: {{triggerFile}}, {{triggerApp}}, {{triggerWindow}},
    /// {{triggerDevice}} and {{triggerDeviceKind}}.
    static func variables(for event: InputEvent) -> [String: JSONValue] {
        switch event {
        case .file(let path): return ["triggerFile": .string(path)]
        case .midi(_, _, _, let value, _): return ["midiValue": .number(Double(value))]
        case .app(_, let b, let title):
            var v: [String: JSONValue] = ["triggerApp": .string(b)]
            if let title { v["triggerWindow"] = .string(title) }
            return v
        case .system(_, let device, let name, let serial):
            var v: [String: JSONValue] = [:]
            if let name { v["triggerDevice"] = .string(name) }
            if let serial { v["triggerDeviceSerial"] = .string(serial) }
            if let device { v["triggerDeviceKind"] = .string(device.rawValue) }
            return v
        default: return [:]
        }
    }

    private func handle(_ event: EngineEvent) {
        onEngineEvent?(event)
        switch event {
        case .runStarted(let r):
            server?.broadcast(event: ["type": "runStarted", "runID": .string(r.id), "name": .string(r.commandName)])
            server?.broadcastSnapshot()
        case .runFinished(let r):
            lock.lock(); let origin = recentRuns.removeValue(forKey: r.id) ?? recentRuns.removeValue(forKey: "pending:" + r.commandID); lock.unlock()
            var e: [String: JSONValue] = ["type": "runFinished", "runID": .string(r.id), "name": .string(r.commandName),
                                          "status": .string(r.status == .failed ? "failed" : "passed")]
            if let f = r.failure { e["message"] = .string(f.message) }
            for (k, v) in origin ?? [:] { e[k] = v }
            server?.broadcast(event: .object(e))
            server?.broadcastSnapshot()
            // A command may have changed what a key shows, such as a track's solo: ask again without waiting.
            if let app = frontmostApp?() {
                Task { [stateWatcher, engine] in _ = await stateWatcher.poll(frontmostApp: app, engine: engine, askNow: true) }
            }
        case .stateChanged:
            server?.broadcastSnapshot()
        default: break
        }
    }

    static func describe(_ event: InputEvent) -> String {
        switch event {
        case .key(let k): return "Shortcut \(k.display)"
        case .midi(let kind, let ch, let n, _, let src): return "MIDI \(kind.rawValue) \(n) ch \(ch)\(src.map { " from \($0)" } ?? "")"
        case .osc(let m): return "OSC \(m.address)"
        case .streamDeck(_, let p): return "Stream Deck key \(p + 1)"
        case .surface(_, let p): return "Surface button \(p + 1)"
        case .app(let kind, let b, let title):
            return "\(AppNames.display(b)) \(kind.display)" + (kind.isWindow ? title.map { " \"\($0)\"" } ?? "" : "")
        case .file(let path): return "New file \(URL(fileURLWithPath: path).lastPathComponent)"
        case .schedule: return "Schedule"
        case .system(let kind, let device, let name, _):
            guard kind.isDevice else { return "This Mac woke" }
            return "\(name ?? device?.display ?? "A device") \(kind == .deviceConnected ? "connected" : "disconnected")"
        case .keypad(let device, let key): return KeypadInput(device: device, key: key).display
        }
    }

    // MARK: OSC

    /// Listens for OSC. "/sonicflow/run <commandID>" runs any command; other addresses go through triggers.
    public func startOSC(port: UInt16, bindAddress: String = "0.0.0.0") throws -> UInt16 {
        osc?.stop()
        let l = OSCListener(port: port) { [weak self] message, _ in
            guard let self else { return }
            if message.address == "/\(AppInfo.folderName.lowercased())/run", case .string(let id)? = message.arguments.first {
                self.run(commandID: id, trigger: "OSC \(message.address)")
            } else {
                self.router.handle(.osc(message))
            }
        }
        try l.start(bindAddress: bindAddress)
        osc = l
        return l.boundPort
    }

    public func stopOSC() { osc?.stop(); osc = nil }

    // MARK: OSC feedback

    /// Every installed pack's OSC feedback. The first pack to claim a port keeps it.
    public var oscFeedback: [OSCFeedback] {
        lock.lock(); defer { lock.unlock() }
        var seen = Set<Int>()
        return library.packs.values.sorted { $0.manifest.id < $1.manifest.id }
            .compactMap(\.manifest.oscFeedback).filter { seen.insert($0.port).inserted }
    }

    /// Listens on each port packs' OSC feedback names, on this Mac only unless `bindAddress` says otherwise,
    /// and sets the state keys its replies map to. Replies also reach OSC triggers. Returns a problem per port
    /// that couldn't be opened, such as one in use.
    @discardableResult
    public func startOSCFeedback(bindAddress: String = "127.0.0.1") -> [String] {
        stopOSCFeedback()
        feedbackBind = bindAddress
        var problems: [String] = []
        for feedback in oscFeedback {
            guard let port = UInt16(exactly: feedback.port) else { continue }
            let rules = feedback.rules
            let l = OSCListener(port: port) { [weak self] message, _ in
                guard let self else { return }
                for (key, value) in OSCFeedback.states(for: message, rules: rules) { self.engine.setState(key, value) }
                if feedback.asksToResubscribe(message) { _ = Self.sendSubscription(feedback) }
                self.notifyReplyWaiters(message)
                self.router.handle(.osc(message))
            }
            do { try l.start(bindAddress: bindAddress); feedbackListeners[port] = l }
            catch { problems.append("OSC feedback on port \(port): \((error as? AutomationError)?.userMessage ?? "\(error)")"); continue }
            // The app may not be open yet; it sends its startup reply when it is, and that resends these.
            _ = Self.sendSubscription(feedback)
        }
        return problems
    }

    private func setReplyWaiter(_ id: UUID, _ waiter: (pattern: String, call: @Sendable () -> Void)?) {
        lock.lock(); replyWaiters[id] = waiter; lock.unlock()
    }

    private func notifyReplyWaiters(_ message: OSCMessage) {
        lock.lock()
        let hits = replyWaiters.filter { Wildcard.matches($0.value.pattern, message.address) }
        for id in hits.keys { replyWaiters[id] = nil }
        lock.unlock()
        for h in hits.values { h.call() }
    }

    public struct OSCCheck: Sendable, Equatable {
        public var pack: String
        public var name: String
        public var answering: Bool
        /// "AbletonOSC is answering.", or why not and what to do.
        public var message: String
    }

    /// Sends each pack's OSC test, for packs for `app` (or every pack), and waits up to `timeout` seconds for
    /// each reply. Listens on the feedback port for the check if nothing is listening there yet.
    public func checkOSCFeedback(app: String? = nil, timeout: TimeInterval = 1.5) async -> [OSCCheck] {
        let packs: [PackManifest] = {
            lock.lock(); defer { lock.unlock() }
            return library.packs.values.map(\.manifest).sorted { $0.id < $1.id }
                .filter { $0.oscFeedback?.test != nil && (app == nil || $0.app == app) }
        }()
        var out: [OSCCheck] = []
        for m in packs {
            guard let feedback = m.oscFeedback, let test = feedback.test, let sub = feedback.subscribe,
                  let port = UInt16(exactly: feedback.port), let to = UInt16(exactly: sub.port) else { continue }
            final class Flag: @unchecked Sendable { let lock = NSLock(); var on = false
                func set() { lock.lock(); on = true; lock.unlock() }
                var value: Bool { lock.lock(); defer { lock.unlock() }; return on } }
            let got = Flag()
            let id = UUID()
            setReplyWaiter(id, (test.reply, { got.set() }))
            // Nothing listening there yet: listen just for this check.
            var temporary: OSCListener?
            if feedbackListeners[port] == nil {
                let l = OSCListener(port: port) { [weak self] message, _ in self?.notifyReplyWaiters(message) }
                do { try l.start(bindAddress: "127.0.0.1"); temporary = l }
                catch {
                    setReplyWaiter(id, nil)
                    out.append(OSCCheck(pack: m.name, name: test.name, answering: false,
                                        message: "Couldn't listen for \(test.name)'s reply: port \(port) is in use by another app."))
                    continue
                }
            }
            let sent = (try? UDP.send(test.message.encoded(), host: sub.host ?? "127.0.0.1", port: to)) != nil
            let deadline = Date().addingTimeInterval(timeout)
            while sent && !got.value && Date() < deadline { try? await Task.sleep(nanoseconds: 20_000_000) }
            temporary?.stop()
            setReplyWaiter(id, nil)
            out.append(got.value
                ? OSCCheck(pack: m.name, name: test.name, answering: true, message: "\(test.name) is answering.")
                : OSCCheck(pack: m.name, name: test.name, answering: false, message: "\(test.name) didn't answer. \(test.fix)"))
        }
        return out
    }

    /// Sends a feedback's subscribe messages. Returns how many went out.
    static func sendSubscription(_ feedback: OSCFeedback) -> Int {
        guard let sub = feedback.subscribe, let port = UInt16(exactly: sub.port) else { return 0 }
        var sent = 0
        for m in sub.messages {
            if (try? UDP.send(m.osc.encoded(), host: sub.host ?? "127.0.0.1", port: port)) != nil { sent += 1 }
        }
        return sent
    }

    /// Asks every pack's app to send its state again, such as from a Listen to Live key.
    @discardableResult
    public func resubscribeOSCFeedback() -> Int { oscFeedback.reduce(0) { $0 + Self.sendSubscription($1) } }

    public func stopOSCFeedback() {
        for l in feedbackListeners.values { l.stop() }
        feedbackListeners = [:]
        feedbackBind = nil
    }

    /// The ports OSC feedback is listening on.
    public var oscFeedbackPorts: [UInt16] { feedbackListeners.values.map(\.boundPort).sorted() }

    // MARK: Devices

    /// Connect and disconnect events for device triggers.
    public let deviceChanges = DeviceChangeTracker()

    /// Draws an SF Symbol (`sf:mic.fill`) as a PNG with the symbol in its alpha. Set by the Mac app; nil elsewhere.
    public var renderSymbol: (@Sendable (String) -> Data?)?
    var iconCache: [String: String] = [:]
    let faderGate = LatestValueGate<Double>()
    let xyGate = LatestValueGate<[Double]>()
    /// Moves of relative faders not yet passed to their command, by surface and item.
    private var faderNudges: [String: Double] = [:]
    /// The part of a 1/127 step each relative fader moved but hasn't yet passed on.
    private var faderCarry: [String: Double] = [:]
    /// The same for `{{surfaceSteps}}`.
    private var faderStepCarry: [String: Double] = [:]
    /// Relative faders whose command is running now; their moves wait and add up.
    private var relativeRunning: Set<String> = []

    /// Hands the current list of one kind of device to device triggers. The first list of each kind is taken as
    /// what was already there.
    /// Called when a phone or tablet connects or disconnects, so the app can show who's connected.
    public var onPhonesChanged: (@Sendable () -> Void)?
    /// A control was touched on a phone or tablet.
    public var onPhoneInput: (@Sendable () -> Void)?

    public func devicesChanged(_ kind: SystemEventInput.Device, names: [String]) {
        for e in deviceChanges.update(kind, names: names) { router.handle(e) }
    }

    /// The same for devices with serial numbers, such as Stream Decks, so two of one model can be told apart.
    public func devicesChanged(_ kind: SystemEventInput.Device, devices: [(name: String, serial: String)]) {
        for e in deviceChanges.update(kind, devices: devices) { router.handle(e) }
    }

    // MARK: Surface server

    /// Starts the phone and tablet server. Port 0 picks a free port.
    public func startSurfaceServer(port: UInt16, webRoot: URL, bindAddress: String = "0.0.0.0", allowNonLocal: Bool = false) throws -> UInt16 {
        let server = SurfaceServer(pairing: pairing, webRoot: webRoot)
        server.backend = self
        server.allowNonLocalPeers = allowNonLocal
        devicesChanged(.phone, names: [])
        server.onConnectedDevicesChanged = { [weak self] names in self?.devicesChanged(.phone, names: names); self?.onPhonesChanged?() }
        server.onInput = { [weak self] in self?.onPhoneInput?() }
        let listener = SocketListener(port: port) { stream in server.handle(stream) }
        try listener.start(bindAddress: bindAddress)
        self.server = server
        self.listener = listener
        return listener.boundPort
    }

    private var localListener: SocketListener?
    /// The port of the loopback-only plain-HTTP listener, for the Mac's own deck window.
    public private(set) var localSurfacePort: UInt16?

    /// Also serves the running surface server on 127.0.0.1, over plain HTTP, so a web view in the Mac app can show
    /// decks and surfaces without trusting the self-signed certificate. Only this Mac can reach it.
    /// `preferredPort` is tried first, so the page keeps its origin, and with it the deck it showed last, between
    /// launches; if it's taken, any free port is used.
    public func startLocalSurfaceListener(preferredPort: UInt16 = 0) throws -> UInt16 {
        if let p = localSurfacePort { return p }
        guard let server else { throw SurfaceServerError.notRunning }
        var l = SocketListener(port: preferredPort) { stream in server.handle(stream) }
        do { try l.start(bindAddress: "127.0.0.1") } catch where preferredPort != 0 {
            l = SocketListener(port: 0) { stream in server.handle(stream) }
            try l.start(bindAddress: "127.0.0.1")
        }
        localListener = l
        localSurfacePort = l.boundPort
        return l.boundPort
    }

    public enum SurfaceServerError: Error, LocalizedError {
        case notRunning
        public var errorDescription: String? { "Turn on phones and tablets in Settings first." }
    }

    public func stopSurfaceServer() {
        localListener?.stop(); localListener = nil; localSurfacePort = nil
        listener?.stop(); listener = nil; server = nil
        #if os(macOS)
        tlsListener?.stop(); tlsListener = nil
        #endif
    }

    #if os(macOS)
    private var tlsListener: TLSListener?
    /// SHA-256 of the surface certificate, shown next to the pairing code so people can check it.
    public private(set) var certificateFingerprint: String?

    /// The Mac app's default: HTTPS and WSS with a self-signed certificate kept in the library.
    public func startSecureSurfaceServer(port: UInt16, webRoot: URL) throws -> UInt16 {
        stopSurfaceServer()
        let identity = try SelfSignedIdentity.loadOrCreate(in: library.root.appendingPathComponent("certificates"),
                                                           hostName: MachineName.network)
        let server = SurfaceServer(pairing: pairing, webRoot: webRoot)
        server.backend = self
        devicesChanged(.phone, names: [])
        server.onConnectedDevicesChanged = { [weak self] names in self?.devicesChanged(.phone, names: names); self?.onPhonesChanged?() }
        server.onInput = { [weak self] in self?.onPhoneInput?() }
        let l = TLSListener(identity: identity) { stream in server.handle(stream) }
        try l.start(port: port, advertisedName: MachineName.computer)
        self.server = server
        tlsListener = l
        certificateFingerprint = identity.fingerprint
        return l.boundPort
    }
    #endif

    /// Where the built surface web app lives: next to the executable, in the app bundle, or in the source tree.
    public static func findSurfaceWebRoot() -> URL? {
        var candidates: [URL] = []
        if let env = ProcessInfo.processInfo.environment["SONICFLOW_SURFACE_ROOT"] { candidates.append(URL(fileURLWithPath: env)) }
        if let res = Bundle.main.resourceURL { candidates.append(res.appendingPathComponent("Surface")) }
        let exe = URL(fileURLWithPath: CommandLine.arguments[0]).resolvingSymlinksInPath().deletingLastPathComponent()
        candidates.append(exe.appendingPathComponent("Surface"))
        var dir = exe
        for _ in 0..<6 {
            candidates.append(dir.appendingPathComponent("Surfaces/dist"))
            dir.deleteLastPathComponent()
        }
        candidates.append(URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("Surfaces/dist"))
        return candidates.first { FileManager.default.fileExists(atPath: $0.appendingPathComponent("index.html").path) }
    }
}

extension Workspace: SurfaceBackend {
    public func snapshot() -> SurfaceSnapshot {
        lock.lock()
        // Top-level decks first, in file order, so packs can order tabs with file names such as 1-tracking.json.
        let decks = library.decks.values.sorted {
            ($0.value.parentID != nil ? 1 : 0, $0.url.lastPathComponent) < ($1.value.parentID != nil ? 1 : 0, $1.url.lastPathComponent)
        }.map(\.value)
        let working = _workingApp
        lock.unlock()
        let state = engine.state
        let views = Deck.forPhones(decks).map { $0.expanded(state: state) }.map { deck in
            SurfaceSnapshot.DeckView(id: deck.id, name: deck.name, rows: deck.rows, columns: deck.columns, parentID: deck.parentID,
                                     buttons: deck.buttons.map { raw in
                                         let b = raw.resolved(with: state)
                                         let running = raw.commandID.map { state["command.\(CommandRef($0).commandID).running"]?.isTruthy ?? false } ?? false
                                         let failed = raw.commandID.flatMap { $0.split(separator: "#").first }.map { state["command.\($0).failed"]?.isTruthy ?? false } ?? false
                                         // A failed key keeps its own colors; phones outline it in red instead.
                                         let shown = failed ? raw.resolvedIgnoringFailure(with: state) : b
                                         return .init(position: b.position, label: SurfaceItem.liveText(shown.label, state: state), color: shown.color, textColor: shown.ink, icon: shown.icon,
                                                      opensDeck: b.subDeckID, active: running || shown.color != raw.color, failed: failed ? true : nil,
                                                      running: running ? true : nil)
                                     }, app: deck.app, appName: deck.app.map(AppNames.display))
        }
        lock.lock()
        let layouts = library.surfaces.values.sorted { $0.url.lastPathComponent < $1.url.lastPathComponent }.map(\.value).filter(\.hasLayout)
        lock.unlock()
        let surfaceViews = layouts.map { Self.surfaceView($0, state: state) }
        var icons: [String: String] = [:]
        let iconNames = views.flatMap { $0.buttons.compactMap(\.icon) } + surfaceViews.flatMap { $0.items.compactMap(\.icon) }
        for name in Set(iconNames) { if let d = iconDataURL(name) { icons[name] = d } }
        let tiles = Dictionary(uniqueKeysWithValues: Set(iconNames).filter { $0.hasPrefix("sf:") }.map { name in
            let hue = SymbolHue.of(name)
            return (name, [hue.top, hue.bottom])
        })
        let running = engine.runningRecords.map { r in
            SurfaceSnapshot.Running(runID: r.id, name: r.commandName,
                                    detail: r.status == .queued ? "Waiting" : r.totalSteps == 0 ? "Step \(r.steps.count)" : "Step \(r.steps.filter { $0.status != .pending }.count) of \(r.totalSteps)")
        }
        let theme = themes.theme(surfaceThemeID) ?? ThemeStore.defaultTheme
        let p = theme.dark
        let colors: [String: String] = [
            "background": p.background, "surface": p.surface, "sidebar": p.sidebar, "border": p.border, "text": p.text,
            "textMuted": p.textMuted, "accent": p.accent, "onAccent": p.onAccent, "success": p.success, "error": p.error, "info": p.info,
            "radius": "\(Int(min(theme.effectiveCornerRadius, 24)))px",
        ]
        return SurfaceSnapshot(macName: library.macName == MachineName.network ? MachineName.computer : library.macName, room: roomName, appName: AppInfo.displayName, decks: views, activeDeckID: views.first { $0.parentID == nil }?.id,
                               running: running, transport: true, mixer: [], theme: colors, icons: icons.isEmpty ? nil : icons,
                               iconTiles: tiles.isEmpty ? nil : tiles,
                               surfaces: surfaceViews.isEmpty ? nil : surfaceViews,
                               workingApp: working.flatMap { w in views.contains { $0.app == w && $0.parentID == nil } ? w : nil })
    }

    /// A free-layout surface as phones draw it: buttons with their state rules applied, faders with their last value.
    static func surfaceView(_ surface: Surface, state: [String: JSONValue]) -> SurfaceSnapshot.SurfaceView {
        // {{name}} in a label reads the chosen preset's value first, such as {{slot}} for "B".
        let labelState = surface.labelState(state)
        let items = surface.drawOrder.map { it -> SurfaceSnapshot.LayoutItem in
            var view = SurfaceSnapshot.LayoutItem(id: it.id, kind: it.kind.rawValue, x: it.x, y: it.y, width: it.width, height: it.height,
                                                  label: it.label, color: it.color, textColor: it.textColor, icon: it.icon)
            switch it.kind {
            case .button:
                let raw = it.asDeckButton
                let commandID = it.commandID.flatMap { $0.split(separator: "#").first.map(String.init) }
                let failed = commandID.map { state["command.\($0).failed"]?.isTruthy ?? false } ?? false
                let running = commandID.map { state["command.\($0).running"]?.isTruthy ?? false } ?? false
                let shown = raw.resolvedIgnoringFailure(with: state)
                view.label = SurfaceItem.liveText(shown.label, state: labelState); view.color = shown.color; view.textColor = shown.ink; view.icon = shown.icon
                view.active = running || shown.color != raw.color ? true : nil
                view.failed = failed ? true : nil
                view.running = running ? true : nil
                view.opens = it.opens.flatMap { $0.isEmpty ? nil : $0 }
            case .fader:
                view.value = it.relative == true ? 0.5 : min(1, max(0, state[it.valueStateKey(surfaceID: surface.id)]?.doubleValue ?? 0))
                view.format = it.valueFormat?.rawValue
                view.relative = it.relative
                view.touch = it.relative == true ? nil : it.touch?.rawValue
                view.release = (it.releaseCommandID ?? "").isEmpty ? nil : true
            case .label:
                // Labels can follow state too: a rule's look, and {{key}} in the text.
                let shown = it.asDeckButton.resolvedIgnoringFailure(with: state)
                view.label = SurfaceItem.liveText(shown.label, state: labelState); view.color = shown.color; view.textColor = shown.textColor
            case .xyPad:
                let keys = SurfaceItem.xyStateKeys(surfaceID: surface.id, itemID: it.id)
                view.value = state[keys.x]?.doubleValue ?? 0.5
                view.valueY = state[keys.y]?.doubleValue ?? 0.5
            case .textField:
                view.keyboard = it.keyboard?.rawValue
            case .list:
                // The rows as they are now; an empty list shows its empty label.
                let rows = it.list?.rows(in: state) ?? []
                view.rows = rows.map { .init(title: $0.item.title, selected: $0.selected ? true : nil) }
                if rows.isEmpty { view.label = it.list?.emptyLabel ?? (it.label.isEmpty ? "Nothing listed yet" : it.label) }
                view.icon = it.list?.icon ?? it.icon
            case .group, .image: break
            }
            return view
        }
        let (w, h) = surface.size
        return .init(id: surface.id, name: surface.name, width: w, height: h, items: items,
                     presets: surface.presets.isEmpty ? nil : surface.presets.map(\.name), preset: surface.chosenPreset(state: state)?.name)
    }

    /// What a command run from a surface gets: the chosen preset's values, under the item's own inputs.
    /// A surface item's inputs: its own, the chosen preset's values, and {{triggerSurface}}, the surface's ID, which
    /// imported SoundFlow scripts read as event.surface.
    func surfaceInputs(_ surfaceID: String, _ own: [String: JSONValue] = [:]) -> [String: JSONValue] {
        lock.lock(); let surface = library.surfaces[surfaceID]?.value; lock.unlock()
        var out = own
        if let surface, !surface.presets.isEmpty { out = surface.inputs(own, state: engine.state) }
        if out["triggerSurface"] == nil { out["triggerSurface"] = .string(surfaceID) }
        return out
    }

    /// Chooses a surface's preset for every phone. Names the surface doesn't have are ignored.
    public func choosePreset(surfaceID: String, name: String, device: PairedDevice) {
        lock.lock(); let surface = library.surfaces[surfaceID]?.value; lock.unlock()
        guard let surface, surface.presets.contains(where: { $0.name == name }) else { return }
        engine.setState(surface.presetStateKey, .string(name))
    }

    // MARK: Icons for phones

    /// Image icons phones may load: inside the library, of a known type, and small.
    public static let iconMaxBytes = Library.iconMaxBytes

    /// A `data:` URL for an icon, or nil for text icons (emoji) and icons that can't be drawn or read.
    func iconDataURL(_ name: String) -> String? {
        lock.lock(); if let hit = iconCache[name] { lock.unlock(); return hit }; lock.unlock()
        var url: String?
        if name.hasPrefix("sf:") {
            url = renderSymbol?(name).map { "data:image/png;base64," + $0.base64EncodedString() }
        } else if let file = Self.iconFile(name, libraryRoot: library.root), let data = try? Data(contentsOf: file), data.count <= Self.iconMaxBytes {
            url = "data:\(HTTPResponse.mimeType(file.pathExtension.lowercased()));base64," + data.base64EncodedString()
        }
        if let url { lock.lock(); iconCache[name] = url; lock.unlock() }
        return url
    }

    /// The library file an image icon names, or nil if it's outside the library or not an image. A surface
    /// must not be able to read other files through a deck's icon.
    public static func iconFile(_ name: String, libraryRoot: URL) -> URL? {
        guard ["png", "jpg", "jpeg", "gif", "webp"].contains((name as NSString).pathExtension.lowercased()) else { return nil }
        let root = libraryRoot.standardizedFileURL.resolvingSymlinksInPath().path
        let candidate = (name.hasPrefix("/") ? URL(fileURLWithPath: name) : libraryRoot.appendingPathComponent(name))
            .standardizedFileURL.resolvingSymlinksInPath()
        guard candidate.path.hasPrefix(root + "/"), FileManager.default.fileExists(atPath: candidate.path) else { return nil }
        return candidate
    }

    public func press(deckID: String, position: Int, device: PairedDevice) {
        lock.lock(); let deck = library.deck(deckID); lock.unlock()
        guard let deck else { return }
        let state = engine.state
        let button = deck.expanded(state: state).button(at: position)
        if let step = button?.pageStep {
            engine.setState(deck.listPageKey, .number(Double(deck.listPage(after: step, state: state))))
            return
        }
        guard let id = button?.commandID else { return }
        lock.lock(); recentRuns["pending:" + id] = ["deckID": .string(deckID), "position": .number(Double(position))]; lock.unlock()
        run(commandID: id, trigger: "Surface: \(device.name)", inputs: button?.inputs ?? [:])
    }

    public func run(commandID: String, device: PairedDevice) {
        lock.lock(); recentRuns["pending:" + commandID] = ["commandID": .string(commandID)]; lock.unlock()
        run(commandID: commandID, trigger: "Surface: \(device.name)")
    }

    public func pressItem(surfaceID: String, itemID: String, device: PairedDevice) {
        lock.lock(); let item = library.surfaces[surfaceID]?.value.item(itemID); lock.unlock()
        guard let item, item.kind == .button, let id = item.commandID else { return }
        lock.lock(); recentRuns["pending:" + id] = ["surfaceID": .string(surfaceID), "itemID": .string(itemID)]; lock.unlock()
        run(commandID: id, trigger: "Surface: \(device.name)", inputs: surfaceInputs(surfaceID))
    }

    /// A fader moved on a phone. Remembers the value for every phone at once, then runs the fader's command
    /// with it, at most once per gate window.
    public func moveFader(surfaceID: String, itemID: String, value: Double, device: PairedDevice) {
        lock.lock(); let item = library.surfaces[surfaceID]?.value.item(itemID); lock.unlock()
        guard let item, item.kind == .fader, item.relative != true, value.isFinite else { return }
        let v = min(1, max(0, value))
        engine.setState(item.valueStateKey(surfaceID: surfaceID), .number((v * 1000).rounded() / 1000))
        guard let id = item.commandID else { return }
        let key = surfaceID + "/" + itemID
        let trigger = "Surface: \(device.name)"
        switch faderGate.submit(key, v) {
        case .runNow: run(commandID: id, trigger: trigger, inputs: surfaceInputs(surfaceID, SurfaceItem.faderInputs(v)))
        case .merged: break
        case .wait(let t):
            DispatchQueue.global().asyncAfter(deadline: .now() + t) { [weak self] in
                guard let self, let latest = self.faderGate.flush(key) else { return }
                self.run(commandID: id, trigger: trigger, inputs: self.surfaceInputs(surfaceID, SurfaceItem.faderInputs(latest)))
            }
        }
    }

    /// The finger lifted off a fader. Runs its release command, once the last move has had its run: with the
    /// position the Mac now holds, or for a relative fader with how far the whole drag moved (`total`).
    public func releaseFader(surfaceID: String, itemID: String, total: Double?, device: PairedDevice) {
        lock.lock(); let item = library.surfaces[surfaceID]?.value.item(itemID); lock.unlock()
        guard let item, item.kind == .fader, let id = item.releaseCommandID, !id.isEmpty else { return }
        let trigger = "Surface: \(device.name)"
        // Wait out the gate window, so the release runs after the last move's run.
        DispatchQueue.global().asyncAfter(deadline: .now() + faderGate.window + 0.02) { [weak self] in
            guard let self else { return }
            let inputs: [String: JSONValue]
            if item.relative == true {
                var carry = 0.0, stepCarry = 0.0
                inputs = SurfaceItem.relativeInputs((total ?? 0).isFinite ? total ?? 0 : 0, carry: &carry,
                                                    stepsPerTravel: item.stepsPerTravel ?? SurfaceItem.defaultStepsPerTravel, stepCarry: &stepCarry)
            } else {
                inputs = SurfaceItem.faderInputs(min(1, max(0, self.engine.state[item.valueStateKey(surfaceID: surfaceID)]?.doubleValue ?? 0)))
            }
            self.run(commandID: id, trigger: trigger, inputs: self.surfaceInputs(surfaceID, inputs))
        }
    }

    /// A relative fader moved. Moves that arrive within one gate window, or while the fader's last run is still
    /// going, add up, so none are lost and a slow command never falls behind: the next run gets the total.
    public func nudgeFader(surfaceID: String, itemID: String, delta: Double, device: PairedDevice) {
        lock.lock(); let item = library.surfaces[surfaceID]?.value.item(itemID); lock.unlock()
        guard let item, item.kind == .fader, item.relative == true, delta.isFinite, delta != 0, let id = item.commandID else { return }
        let key = "relative:" + surfaceID + "/" + itemID
        let trigger = "Surface: \(device.name)"
        let steps = item.stepsPerTravel ?? SurfaceItem.defaultStepsPerTravel
        lock.lock()
        faderNudges[key, default: 0] += max(-1, min(1, delta))
        let busy = relativeRunning.contains(key)
        lock.unlock()
        // The run in flight picks these moves up when it finishes.
        if busy { return }
        switch faderGate.submit(key, 0) {
        case .runNow: runRelative(key: key, commandID: id, trigger: trigger, steps: steps)
        case .merged: break
        case .wait(let t):
            DispatchQueue.global().asyncAfter(deadline: .now() + t) { [weak self] in
                guard let self, self.faderGate.flush(key) != nil else { return }
                self.runRelative(key: key, commandID: id, trigger: trigger, steps: steps)
            }
        }
    }

    private func relativeRunFinished(key: String, commandID: String, trigger: String, steps: Int) {
        lock.lock(); relativeRunning.remove(key); lock.unlock()
        runRelative(key: key, commandID: commandID, trigger: trigger, steps: steps)
    }

    /// Runs a relative fader's command with the moves so far, unless a run is in flight, then again as long as
    /// moves came in while it ran.
    private func runRelative(key: String, commandID: String, trigger: String, steps: Int) {
        lock.lock()
        guard !relativeRunning.contains(key), let d = faderNudges.removeValue(forKey: key) else { lock.unlock(); return }
        var carry = faderCarry[key] ?? 0, stepCarry = faderStepCarry[key] ?? 0
        let inputs = SurfaceItem.relativeInputs(d, carry: &carry, stepsPerTravel: steps, stepCarry: &stepCarry)
        faderCarry[key] = carry; faderStepCarry[key] = stepCarry
        relativeRunning.insert(key)
        lock.unlock()
        // The key is "relative:<surface>/<item>".
        let surfaceID = String(key.dropFirst("relative:".count).split(separator: "/").first ?? "")
        let task = run(commandID: commandID, trigger: trigger, inputs: surfaceInputs(surfaceID, inputs))
        Task { [weak self] in
            _ = await task.value
            guard let self else { return }
            self.relativeRunFinished(key: key, commandID: commandID, trigger: trigger, steps: steps)
        }
    }

    /// Text was typed into a text field on a phone and sent with Go. Remembers it in the field's state key, so
    /// a label can show it, and runs the field's command with it as {{surfaceText}}.
    public func submitText(surfaceID: String, itemID: String, text: String, device: PairedDevice) {
        lock.lock(); let item = library.surfaces[surfaceID]?.value.item(itemID); lock.unlock()
        guard let item, item.kind == .textField else { return }
        let t = String(text.trimmingCharacters(in: .whitespacesAndNewlines).filter { !$0.isNewline && $0 != "\0" }.prefix(SurfaceItem.maxTextLength))
        guard !t.isEmpty else { return }
        engine.setState(SurfaceItem.faderStateKey(surfaceID: surfaceID, itemID: itemID), .string(t))
        guard let id = item.commandID, !id.isEmpty else { return }
        lock.lock(); recentRuns["pending:" + id] = ["surfaceID": .string(surfaceID), "itemID": .string(itemID)]; lock.unlock()
        run(commandID: id, trigger: "Surface: \(device.name)", inputs: surfaceInputs(surfaceID, ["surfaceText": .string(t)]))
    }

    /// A list's row was tapped on a phone: runs the list's command with that row's inputs, as a list deck's key does.
    /// The row is looked up in the list as it is now, so a row that has gone since the phone drew it does nothing.
    public func pickRow(surfaceID: String, itemID: String, row: Int, device: PairedDevice) {
        lock.lock(); let item = library.surfaces[surfaceID]?.value.item(itemID); lock.unlock()
        guard let item, item.kind == .list, let list = item.list, !list.commandID.isEmpty else { return }
        let items = list.items(in: engine.state)
        guard row >= 0, row < items.count else { return }
        lock.lock(); recentRuns["pending:" + list.commandID] = ["surfaceID": .string(surfaceID), "itemID": .string(itemID), "row": .number(Double(row))]; lock.unlock()
        run(commandID: list.commandID, trigger: "Surface: \(device.name)", inputs: surfaceInputs(surfaceID, items[row].inputs))
    }

    /// An XY pad moved on a phone. Remembers the point for every phone, then runs the pad's command with it,
    /// at most once per gate window; the last point always runs.
    public func moveXY(surfaceID: String, itemID: String, x: Double, y: Double, device: PairedDevice) {
        lock.lock(); let item = library.surfaces[surfaceID]?.value.item(itemID); lock.unlock()
        guard let item, item.kind == .xyPad, x.isFinite, y.isFinite else { return }
        let px = min(1, max(0, x)), py = min(1, max(0, y))
        let keys = SurfaceItem.xyStateKeys(surfaceID: surfaceID, itemID: itemID)
        engine.setState(keys.x, .number((px * 1000).rounded() / 1000))
        engine.setState(keys.y, .number((py * 1000).rounded() / 1000))
        guard let id = item.commandID else { return }
        let key = "xy:" + surfaceID + "/" + itemID
        let trigger = "Surface: \(device.name)"
        switch xyGate.submit(key, [px, py]) {
        case .runNow: run(commandID: id, trigger: trigger, inputs: surfaceInputs(surfaceID, SurfaceItem.xyInputs(x: px, y: py)))
        case .merged: break
        case .wait(let t):
            DispatchQueue.global().asyncAfter(deadline: .now() + t) { [weak self] in
                guard let self, let p = self.xyGate.flush(key), p.count == 2 else { return }
                self.run(commandID: id, trigger: trigger, inputs: self.surfaceInputs(surfaceID, SurfaceItem.xyInputs(x: p[0], y: p[1])))
            }
        }
    }

    public func transport(_ action: String, device: PairedDevice) {
        // A library command with this ID wins, so studios can map transport to anything.
        let custom = "transport.\(action)"
        lock.lock()
        let hasCustom = library.command(custom) != nil
        // The phone's transport key shows how it ended.
        if hasCustom || transportKeys[action] != nil { recentRuns["pending:" + custom] = ["transport": .string(action)] }
        lock.unlock()
        if hasCustom { run(commandID: custom, trigger: "Surface: \(device.name)"); return }
        guard let keys = transportKeys[action] else { return }
        let cmd = Command(id: custom, name: action == "rtz" ? "Return to start" : action.capitalized,
                          steps: [Step(action: "keys.press", ["key": .string(keys)])])
        let engine = self.engine
        Task { _ = await engine.run(cmd, options: RunOptions(trigger: "Surface: \(device.name)")) }
    }

    public func search(_ query: String) -> [SearchResult] {
        lock.lock(); defer { lock.unlock() }
        return library.search(query)
    }

    /// The icon of the first deck key that runs the command, or one for a script or a macro, as in the Mac's Library.
    public func icon(forCommand id: String) -> CommandIcon? {
        lock.lock()
        let key = library.sortedDecks.lazy.flatMap(\.buttons).first {
            $0.icon?.hasPrefix("sf:") == true && $0.commandID.map { CommandRef($0).commandID } == CommandRef(id).commandID
        }
        let script = library.command(id)?.kind.isScript == true
        lock.unlock()
        let name = key?.icon ?? (script ? "sf:curlybraces" : "sf:list.bullet")
        let hue = SymbolHue.of(name)
        return CommandIcon(name: name, picture: iconDataURL(name), tile: [hue.top, hue.bottom])
    }
}

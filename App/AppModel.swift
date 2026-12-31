import SwiftUI
import AppKit
import Observation
import Engine
import Actions
import Core
import Server
import Sync
import Themes
import Triggers
import ScriptAPI

enum Screen: String, CaseIterable, Identifiable, Hashable {
    case library, packs, decks, surfaces, triggers, team, branding, sync, connections, settings, troubleshooting, help
    var id: String { rawValue }
    var title: String {
        switch self {
        case .connections: return "Devices"
        case .troubleshooting: return "Troubleshooting"
        default: return rawValue.capitalized
        }
    }
    /// Command-1 to Command-9 in the Go menu, in sidebar order; the Studio screens follow without keys.
    static let goOrder: [Screen] = [.library, .packs, .decks, .surfaces, .triggers, .connections, .settings, .troubleshooting, .help, .team, .branding, .sync]
}

/// Settings kept in UserDefaults. Library content lives in files; these are per-Mac preferences.
struct Preferences: Codable, Equatable {
    var onboarded = false
    var userName = NSFullUserName()
    var design: Design = .console
    var themeID = "console-amber"
    var mode: Theme.Mode = .dark
    var accent: String?
    var density: Theme.Density = .regular
    var textScale: Double = 1
    var buttonShape: Theme.ButtonShape = .rounded
    var showSidebarLabels = true
    var switchDecksWithApp = true
    var clickSounds = false
    var daws: [String] = []
    var surfaceServerOn = false
    var surfacePort: Int = 8443
    var oscOn = false
    var oscPort: Int = 8000
    var paletteHotkey = "ctrl+opt+space"
    var panicKey = "ctrl+opt+cmd+period"
    var pauseShortcutsKey = "ctrl+opt+cmd+slash"
    var roomName = ""
    var machineVariables: [String: String] = [:]
    var syncPullMinutes = 5
    var pushOnSave = true
    var keepTriggersLocal = true
    var showFloatingStrip = false
    var stripCommands: [String] = []
    /// The pack index Library > Browse packs reads. Nil means the website's.
    var packIndexURL: String?
    /// Per Stream Deck, by serial number: the name you gave it, its brightness and the deck it starts on.
    var streamDeckNames: [String: String] = [:]
    var streamDeckBrightness: [String: Int] = [:]
    var streamDeckDecks: [String: String] = [:]
    /// Check my DAW has run once: ticks Get started.
    var checkedDAW = false
    /// Get started is hidden on the Help screen.
    var getStartedHidden = false
    /// Setup was asked to bring SoundFlow scripts: Get started leads with the steps for switching.
    var fromSoundFlow = false
    /// The editor tour was taken or turned down, so the editor stops offering it.
    var editorTourDone = false

    /// The settings you type, which are saved letter by letter with nothing on screen to show it. The rest are switches
    /// and choices that move when you change them.
    var typed: [String] {
        [userName, roomName, paletteHotkey, panicKey, pauseShortcutsKey, "\(surfacePort)", "\(oscPort)"]
            + [machineVariables, streamDeckNames].flatMap { d in d.sorted { $0.key < $1.key }.flatMap { [$0.key, $0.value] } }
    }

    static let key = "preferences.v1"
    /// Saved values laid over the defaults, so adding a setting never resets the others.
    static func load() -> Preferences {
        if ScreenTour.isOn { return Preferences() }
        guard let d = UserDefaults.standard.data(forKey: key),
              let stored = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any],
              let defaultsData = try? JSONEncoder().encode(Preferences()),
              let defaults = (try? JSONSerialization.jsonObject(with: defaultsData)) as? [String: Any],
              let merged = try? JSONSerialization.data(withJSONObject: defaults.merging(stored) { _, saved in saved }),
              let p = try? JSONDecoder().decode(Preferences.self, from: merged) else { return Preferences() }
        return p
    }
    func save() { if !ScreenTour.isOn, let d = try? JSONEncoder().encode(self) { UserDefaults.standard.set(d, forKey: Self.key) } }
}

/// Used from the main thread. Callbacks from engine, MIDI and network threads hop to main first.
@Observable
final class AppModel {
    /// When setup last asked for each permission, by its raw value; not saved. Setup offers a reset when one stays off.
    var permissionAskedAt: [String: Date] = [:]
    let workspace: Workspace
    let host = MacHost()
    var prefs = Preferences.load() { didSet { if prefs != oldValue { prefs.save(); applyPreferences(old: oldValue) } } }

    // Navigation
    var screen: Screen = .library { didSet { if screen != oldValue { sessionLog.record(.screen, "Opened \(screen.title)") } } }
    /// Bumped by Find Command (Command-F); the Library's search field takes focus when it changes.
    var librarySearchRequest = 0
    var selectedCommandID: String? {
        didSet { if let id = selectedCommandID, id != oldValue { editorTabs.open(id, keep: Set(drafts.keys)) } }
    }
    /// Commands open as tabs in the editor, kept between launches.
    var editorTabs: EditorTabs = (UserDefaults.standard.data(forKey: "sf.editorTabs")).flatMap { try? JSONDecoder().decode(EditorTabs.self, from: $0) } ?? EditorTabs() {
        didSet { if !ScreenTour.isOn, editorTabs != oldValue, let data = try? JSONEncoder().encode(editorTabs) { UserDefaults.standard.set(data, forKey: "sf.editorTabs") } }
    }
    /// Unsaved edits in editor tabs, by command ID, so switching tabs keeps them. Not kept between launches.
    var drafts: [String: Command] = [:]

    /// The editor tour, while it's open.
    var editorTour: EditorTour?

    /// Opens the tour on the command showing if it's one you can edit: the script tour on a script, the macro tour
    /// on a macro. Otherwise it opens the macro tour on a new macro.
    func startEditorTour() {
        screen = .library
        var kind: EditorTour.Kind?
        if let item = selectedCommandID.flatMap({ library.commands[$0] }), case .personal = item.layer {
            if case .script = item.value.kind { kind = .script } else { kind = .macro }
        }
        if kind == nil { _ = newCommand() }
        editorTour = EditorTour(kind: kind ?? .macro)
        prefs.editorTourDone = true
    }

    func tour(_ event: EditorTour.Event) {
        guard editorTour != nil else { return }
        editorTour?.handle(event)
        if editorTour?.finished == true { editorTour = nil }
    }

    func skipTourStop() {
        editorTour?.skip()
        if editorTour?.finished == true { editorTour = nil }
    }

    func endEditorTour() { editorTour = nil }

    /// Shows the editor tab to the right (1) or left (-1) of the one showing, wrapping round.
    func switchEditorTab(by step: Int) {
        let ids = editorTabs.ids
        guard !ids.isEmpty else { return }
        screen = .library
        let i = selectedCommandID.flatMap(ids.firstIndex(of:)) ?? 0
        selectedCommandID = ids[((i + step) % ids.count + ids.count) % ids.count]
    }
    var selectedDeckID: String?

    // Live state
    var runs: [RunRecord] = []
    var running: [RunRecord] = []
    var libraryVersion = 0
    var midiDevices: [String] = []
    var streamDecks: [StreamDeckManager.Device] = []
    var connectedSurfaces: [PairedDevice] = []
    var pairingCode: String?
    var surfaceURL: String?
    var serverError: String?
    var syncStatus: SyncStatus = .off

    /// Where something is saved, by the name people know: a pack's own name, not its ID.
    func layerName(_ layer: Layer) -> String {
        if case .pack(let id) = layer { return library.packs[id]?.manifest.name ?? id }
        return "\(layer)"
    }
    var conflicts: [SyncConflict] = []
    var learning: ((TriggerInput) -> Void)?
    var lastLearned: TriggerInput?
    /// A message that needs reading, such as what went wrong. For "that worked", call `did`.
    var toast: String? {
        didSet {
            guard let toast else { return }
            toastCount += 1
            if toast != oldValue { sessionLog.record(.message, toast) }
        }
    }
    /// Counts messages, so the same one twice in a row is shown, and timed, again.
    private(set) var toastCount = 0
    /// What the app last said back, while it shows. Set by `did`.
    var reply: Reply?
    @ObservationIgnored var lastReplyID = 0
    @ObservationIgnored var settingsReply: Task<Void, Never>?
    /// How often each input's light has blinked. Set by `saw`.
    var blinks: [InputLight: Int] = [:]
    @ObservationIgnored var lastBlink: [InputLight: Date] = [:]
    /// Screens, runs and messages since the app opened, kept on this Mac to go with feedback.
    @ObservationIgnored private(set) lazy var sessionLog = SessionLog(directory: library.logsURL)
    /// The feedback being written in Help > Send Feedback.
    let feedback = FeedbackDraft()
    /// Set at launch when the last session ended in a crash, until the person answers.
    var crashToReport: CrashReport?
    /// A file opened from Finder or the menu, shown in the import sheet.
    var pendingOpen: URL?
    /// The pack index as last read on the Packs screen, for update badges.
    var packIndex: PackIndex?
    /// Installed packs the index has a newer version of.
    var packUpdates: Int {
        guard let index = packIndex else { return 0 }
        let installed = library.packs.mapValues(\.manifest.version)
        return index.packs.filter { if case .update = PackIndex.status(of: $0, installed: installed) { return true }; return false }.count
    }
    /// Set by Setup when the person wants to bring AppleScripts over.
    var pendingAppleScriptImport = false
    /// Set by onboarding to open the SoundFlow script import once the library shows.
    var pendingSoundFlowImport = false
    /// Set by Troubleshooting so the command editor starts a step-through when it opens.
    var pendingStepThrough: String?
    /// Troubleshooting's "Open the step": the command to open and the zero-based step to select.
    var pendingStepFocus: (commandID: String, step: Int)?
    /// Set by the script editor's gutter to show this run on Troubleshooting.
    var pendingRunID: String?
    /// A help article to show, by file name in Docs.
    var helpTopic: String?

    func openHelp(_ topic: String) {
        helpTopic = topic
        if prefs.onboarded { screen = .help }
    }
    var permissionsTick = 0

    // Services
    private var hotkeys: HotkeyTap?
    private var midi: MIDIInputMonitor?
    private var appEvents: AppEventMonitor?
    private let streamDeck = StreamDeckManager()
    /// Draws and moves the keys of every Stream Deck.
    private let stage = StreamDeckStage()
    private let xkeys = XKeysManager()
    /// X-keys keypads connected now, by model name.
    var keypads: [String] = []
    @ObservationIgnored private var keypadEventsReady = false
    private var watcher: FolderWatcher?
    /// Watches the personal folder, so a command, deck or trigger file edited in another app, a script
    /// or an AI agent shows up without a restart. The app's own saves don't count (see `reload()`).
    private var personalWatcher: FolderWatcher?
    private var syncTimer: Timer?
    private var frontmostObserver: NSObjectProtocol?
    private var windowTimer: Timer?
    private var lastAutoDeckID: String?
    var deckOnStreamDeck: [String: String] = [:]

    init() {
        let root = ScreenTour.folder?.appendingPathComponent("library", isDirectory: true) ?? Library.defaultRoot
        do {
            workspace = try Workspace(root: root, host: host, registerPlatformActions: { MacActions.register($0) })
        } catch {
            // The library folder couldn't be made. Fall back to a temporary one so the app still opens and can explain.
            let tmp = FileManager.default.temporaryDirectory.appendingPathComponent(AppInfo.folderName)
            workspace = try! Workspace(root: tmp, host: host, registerPlatformActions: { MacActions.register($0) })
            serverError = "Couldn't open the library at \(root.path): \(error.localizedDescription)"
        }
        workspace.library.author = prefs.userName
        workspace.engine.scriptRunner = JSRunner()
        workspace.roomName = prefs.roomName.isEmpty ? nil : prefs.roomName
        workspace.surfaceThemeID = prefs.themeID
        if let keys = UserDefaults.standard.dictionary(forKey: "transportKeys") as? [String: String] { workspace.transportKeys = keys }
        // Called from the engine's threads, so it reads the saved copy rather than this object.
        host.variables = {
            let saved = Preferences.load()
            var v: [String: JSONValue] = [:]
            for (k, val) in saved.machineVariables { v[k] = .string(val) }
            if !saved.roomName.isEmpty { v["room"] = .string(saved.roomName) }
            return v
        }
        host.chooserHandler = { [weak self] prompt, options, device in
            guard let self else { return nil }
            return try await self.chooseOnStreamDeck(prompt, options: options, device: device)
        }
        host.deckHandler = { [weak self] deck, device in
            guard let self else { return "SonicFlow is closing." }
            return try self.showDeck(deck, on: device)
        }
        workspace.onEngineEvent = { [weak self] event in
            Task { @MainActor in self?.handle(event) }
        }
        workspace.onPhonesChanged = { [weak self] in
            Task { @MainActor in guard let self else { return }; self.connectedSurfaces = self.workspace.server?.connectedDevices ?? [] }
        }
        workspace.onPhoneInput = { [weak self] in
            Task { @MainActor in self?.saw(.phone) }
        }
        workspace.router.context = { Frontmost.context() }
        workspace.router.isTyping = { Frontmost.isTyping() }
        runs = workspace.runLog.recent(limit: 200)
        installStarterPacksIfNeeded()
    }

    var library: Library { workspace.library }
    var engine: Engine { workspace.engine }

    var theme: Theme { workspace.themes.theme(prefs.themeID) ?? ThemeStore.defaultTheme }

    /// For panels outside the main window, which don't see the window's color scheme.
    var currentPalette: Palette {
        palette(darkAppearance: prefs.mode == .auto ? NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua : prefs.mode == .dark)
    }

    /// increasedContrast follows macOS's Increase Contrast: the main window passes its environment's value, panels ask AppKit.
    func palette(darkAppearance: Bool, increasedContrast: Bool? = nil) -> Palette {
        var t = theme
        t.mode = prefs.mode
        t.design = prefs.design
        t.density = prefs.density
        t.buttons.shape = prefs.buttonShape
        if let a = prefs.accent { t.setAccent(a) }
        return Palette(theme: t, darkAppearance: darkAppearance, textScale: prefs.textScale,
                       increasedContrast: increasedContrast ?? NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast)
    }

    /// The colors for what's drawn as hardware, such as a deck's body and keys, which stay dark in a light window.
    func hardwarePalette(_ p: Palette) -> Palette {
        guard !p.isDark else { return p }
        var t = theme
        t.mode = .dark
        if let a = prefs.accent { t.setAccent(a) }
        var dark = Palette(theme: t, darkAppearance: true)
        dark.textScale = p.textScale; dark.controlHeight = p.controlHeight; dark.radius = p.radius; dark.spacing = p.spacing
        return dark
    }

    // MARK: Start-up

    func start() {
        sessionLog.start("\(AppInfo.displayName) \(AppInfo.version)")
        if let opened = sessionLog.previousEndedEarly {
            crashToReport = CrashReport.latest(since: opened)
            // macOS can take a few seconds to write a report, longer than it takes to open the app again.
            if crashToReport == nil {
                DispatchQueue.main.asyncAfter(deadline: .now() + 10) { [weak self] in self?.crashToReport = CrashReport.latest(since: opened) }
            }
        }
        // Phones can't draw SF Symbols, so the Mac draws them for the surface snapshot.
        workspace.renderSymbol = { ButtonRenderer.symbolPNG($0) }
        startTriggers()
        streamDeck.onChange = { [weak self] devices in
            Task { @MainActor in
                guard let self else { return }
                self.streamDecks = devices
                self.stage.connected(devices)
                // By model name and serial number, which stay the same when a Stream Deck is renamed in Settings.
                self.workspace.devicesChanged(.streamDeck, devices: devices.map { (name: $0.model.name, serial: $0.id) })
                for d in devices { d.setBrightness(StreamDeckSetup.brightness(self.prefs.streamDeckBrightness[d.id])) }
                self.refreshStreamDecks()
            }
        }
        streamDeck.onKey = { [weak self] device, key in
            Task { @MainActor in
                // First, so the key answers whatever the press does.
                self?.stage.press(key, on: device)
                self?.streamDeckPressed(device, key)
            }
        }
        streamDeck.onKeyUp = { [weak self] device, key in
            Task { @MainActor in self?.stage.release(key, on: device) }
        }
        streamDeck.onDial = { [weak self] device, event in
            Task { @MainActor in
                self?.stage.answer(event, on: device)
                self?.streamDeckDial(device, event)
            }
        }
        streamDeck.start()
        xkeys.onChange = { [weak self] devices in
            Task { @MainActor in
                guard let self else { return }
                self.keypads = devices.map(\.model.name)
                // By model name, such as "X-keys XK-24", for "A device connects" triggers, once launch's keypads are in.
                if self.keypadEventsReady { self.workspace.devicesChanged(.keypad, names: self.keypads) }
                self.refreshKeypadLights()
            }
        }
        xkeys.onKey = { [weak self] device, key in
            let name = device.model.name
            Task { @MainActor in self?.input(.keypad(device: name, key: key)) }
        }
        xkeys.onHardwareMode = { [weak self] name in
            Task { @MainActor in
                self?.toast = "\(name) is in Hardware Mode, so it types its own stored keys and SonicFlow can't see its presses. Switch it back with X-keys' own software."
            }
        }
        xkeys.start()
        // Keypads plugged in at launch arrive in the first moments; they are what was already there, not connections.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
            guard let self else { return }
            self.workspace.devicesChanged(.keypad, names: self.keypads)
            self.keypadEventsReady = true
        }
        if prefs.surfaceServerOn { startSurfaceServer() }
        if prefs.oscOn { startOSC() }
        startSync()
        startPersonalWatch()
        // Lights keys from ticked menu items, such as Loop Playback, while the app that owns them is in front.
        workspace.frontmostApp = { AppFamily.canonical(optional: NSWorkspace.shared.frontmostApplication?.bundleIdentifier) }
        workspace.startStateWatches()
        // Packs such as Ableton Live over OSC report state, like whether Live is playing, as OSC replies.
        let feedbackProblems = workspace.startOSCFeedback()
        if !feedbackProblems.isEmpty { toast = feedbackProblems.joined(separator: "\n") }
        frontmostObserver = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] note in
            let id = (note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleIdentifier
            Task { @MainActor in self?.frontmostChanged(id) }
        }
        // Window titles change without an app switch, as between Pro Tools' Edit and Mix windows.
        windowTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.frontmostChanged(nil, windowOnly: true); self?.checkAttention() }
        }
    }

    /// Commands made from pasted SoundFlow scripts, by ID.
    var soundFlowImports: [String] {
        library.commands.values.filter { $0.layer == .personal && $0.value.tags.contains("soundflow") }.map(\.value.id)
    }

    /// What Get started on the Help screen ticks off.
    var getStartedFacts: GetStarted.Facts {
        GetStarted.Facts(ranCommand: !runs.isEmpty, checkedDAW: prefs.checkedDAW,
                         madeCommand: library.commands.values.contains { $0.layer == .personal && !$0.value.id.hasPrefix("util-") },
                         hasShortcut: !library.triggers.isEmpty,
                         hasDevice: !streamDecks.isEmpty || !workspace.pairing.devices.isEmpty,
                         madeSurface: library.surfaces.values.contains { $0.layer == .personal },
                         fromSoundFlow: prefs.fromSoundFlow || NSWorkspace.shared.urlForApplication(withBundleIdentifier: "org.soundflow.sfsx") != nil,
                         soundFlowImports: soundFlowImports.count,
                         soundFlowImportsWithTrigger: soundFlowImports.filter { id in library.triggers.contains { CommandRef($0.commandID).commandID == id } }.count,
                         soundFlowOpen: !NSRunningApplication.runningApplications(withBundleIdentifier: "org.soundflow.sfsx").isEmpty)
    }

    /// The deck setup offers to show on a new Stream Deck or phone: the first chosen DAW's main deck.
    var setupDeck: Deck? {
        let decks = library.decks.values.map(\.value)
        // A Stream Deck's own size; phones show any grid, so they get the common 5 × 3.
        let size = streamDecks.first.map { (rows: $0.model.rows, columns: $0.model.columns) } ?? (rows: 3, columns: 5)
        for daw in prefs.daws { if let id = AppNames.bundleID(forName: daw), let d = GetStarted.deck(forApp: id, in: decks, fitting: size) { return d } }
        return nil
    }

    /// A phone surface made for your DAW, such as the Pro Tools pack's tracking surface: setup offers it on
    /// paired phones in place of a deck, since it was laid out for a phone.
    var setupSurface: Surface? {
        let surfaces = library.surfaces.values.map(\.value)
        for daw in prefs.daws { if let id = AppNames.bundleID(forName: daw), let s = GetStarted.surface(forApp: id, in: surfaces) { return s } }
        return nil
    }

    /// Why the menu bar icon shows a warning, or nil when nothing needs attention. Checked once a second.
    var attention: String?

    func checkAttention() {
        let now: String?
        if !AXIsProcessTrusted() { now = "SonicFlow needs Accessibility to press keys and menus." }
        else if !workspace.stateWatcher.paused.isEmpty { now = "A key light can't read its menu. See Troubleshooting." }
        else { now = nil }
        if now != attention { attention = now }
    }

    func startTriggers() {
        workspace.router.triggers = library.triggers
        if hotkeys == nil {
            let tap = HotkeyTap(keyName: { SyntheticInput.keyName(for: $0) }) { [weak self] chord in
                guard let self else { return false }
                return self.keyPressed(chord)
            }
            hotkeys = tap
        }
        _ = hotkeys?.start()
        if midi == nil {
            let m = MIDIInputMonitor { [weak self] event in
                Task { @MainActor in _ = self?.input(event) }
            }
            m.onDevicesChanged = { [weak self] names in
                Task { @MainActor in
                    self?.midiDevices = names
                    self?.workspace.devicesChanged(.midi, names: names)
                }
            }
            _ = m.start()
            midi = m
        }
        if appEvents == nil {
            let monitor = AppEventMonitor(router: workspace.router)
            monitor.start()
            appEvents = monitor
            workspace.events.onSkipped = { [weak self] trigger in
                Task { @MainActor in self?.toast = "Skipped \(trigger.input.displayName): this Mac was asleep or SonicFlow was closed." }
            }
            workspace.events.start()
        }
    }

    var hotkeysActive: Bool { hotkeys?.isRunning ?? false }

    private func keyPressed(_ chord: KeyChord) -> Bool {
        if chord == KeyChord(parsing: prefs.panicKey) { panic(); return true }
        if chord == KeyChord(parsing: prefs.paletteHotkey) { NotificationCenter.default.post(name: .showPalette, object: nil); return true }
        if chord == KeyChord(parsing: prefs.pauseShortcutsKey) { toggleShortcutsPaused(); return true }
        // While paused, keys go straight to the front app, as when typing a track name. MIDI, OSC and Stream Deck still work.
        if shortcutsPaused && learning == nil { return false }
        if learning != nil {
            if chord == KeyChord("escape") { learning = nil; return true }
            return input(.key(chord))
        }
        guard workspace.router.hasHotkey(chord) else { return false }
        return input(.key(chord))
    }

    /// Every hardware and keyboard input comes through here, so learn mode can catch it.
    @discardableResult
    func input(_ event: InputEvent) -> Bool {
        switch event {
        case .key: saw(.shortcuts)
        case .midi: saw(.midi)
        default: break
        }
        // Just after Learn caught a CC, its next messages say what kind of control it is.
        if var f = learnFollow, case .midi(.cc, let ch, let num, let value, let src) = event,
           f.input.number == num, f.input.channel == nil || f.input.channel == ch, f.input.source == nil || f.input.source == src {
            f.values.append(value); learnFollow = f
            return true
        }
        if let l = learning {
            if case .midi(_, _, _, let value, _) = event, value == 0 { return false }
            learning = nil
            let i = TriggerResolver.input(from: event)
            lastLearned = i
            l(i)
            if case .midi(let m) = i, m.kind == .cc, case .midi(_, _, _, let value, _) = event {
                learnFollow = LearnFollow(input: m, values: [value], handler: l)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in self?.finishLearnFollow() }
            }
            return true
        }
        return workspace.router.handle(event)
    }

    /// A CC Learn just caught, and the values it sent since.
    struct LearnFollow { var input: MIDIInput; var values: [Int]; var handler: (TriggerInput) -> Void }
    @ObservationIgnored private var learnFollow: LearnFollow?

    /// Sets an encoder or fader mode on the learned CC when its values make it clear.
    private func finishLearnFollow() {
        guard let f = learnFollow else { return }
        learnFollow = nil
        guard let guess = MIDIInput.guessMode(values: f.values), guess.mode != .press else { return }
        var m = f.input
        m.mode = guess.mode; m.encoding = guess.encoding
        lastLearned = .midi(m)
        f.handler(.midi(m))
        toast = guess.mode == .relative ? "That looks like an endless encoder. Its mode is set to match." : "That looks like a fader or knob. Its mode is set to Value."
    }

    /// Keyboard shortcuts only; the panic, palette and pause keys keep working. Not saved: a restart turns them back on.
    var shortcutsPaused = false

    func toggleShortcutsPaused() {
        shortcutsPaused.toggle()
        let key = KeyChord(parsing: prefs.pauseShortcutsKey)?.display ?? prefs.pauseShortcutsKey
        if shortcutsPaused { did("Keyboard shortcuts paused. Press \(key) to turn them back on.", .off) } else { did("Keyboard shortcuts are on") }
    }

    func panic() {
        finishChooser(.failure(AutomationError.stoppedByPanic))
        engine.panic()
        did("Stopped everything", .stopped)
    }

    // MARK: Running

    func run(_ commandID: String, trigger: String = "App", dryRun: Bool = false, inputs: [String: JSONValue] = [:],
             stepGate: (@Sendable (StepRecord) async -> StepDecision)? = nil, from step: Int? = nil) {
        let engine = self.engine
        Task.detached {
            _ = await engine.run(commandID: commandID, options: RunOptions(dryRun: dryRun, inputs: inputs, trigger: trigger, stepGate: stepGate,
                                                                           startAtStep: step))
        }
    }

    func run(_ command: Command, trigger: String = "Editor", dryRun: Bool = false, stepGate: (@Sendable (StepRecord) async -> StepDecision)? = nil) {
        let engine = self.engine
        Task.detached {
            _ = await engine.run(command, options: RunOptions(dryRun: dryRun, trigger: trigger, stepGate: stepGate, reviewed: true))
        }
    }

    private func handle(_ event: EngineEvent) {
        switch event {
        case .runStarted(let r):
            running.removeAll { $0.id == r.id }
            running.append(r)
            sessionLog.record(.started, "\(r.commandName)\(r.dryRun ? " (dry run)" : "")\(r.trigger.map { " from \($0)" } ?? "")")
            if !r.dryRun { stage.started(r.commandID) }
            refreshKeypadLights()
        case .stepStarted(let id, _), .stepFinished(let id, _):
            if let i = running.firstIndex(where: { $0.id == id }) {
                running[i] = engine.runningRecords.first { $0.id == id } ?? running[i]
            }
        case .runFinished(let r):
            running.removeAll { $0.id == r.id }
            runs.insert(r, at: 0)
            sessionLog.record(r.status == .failed || r.status == .passedWithErrors ? .failed : .passed, "\(r.commandName): \(statusText(r.status, dry: r.dryRun)), \(r.headline)\(r.failure.map { ". \($0.message)" } ?? "")")
            if runs.count > 500 { runs.removeLast(runs.count - 500) }
            if r.status == .failed {
                toast = "\(r.commandName): \(r.headline)"
                if !r.dryRun { showFailure(r) }
            }
            // The failure above stays longer, with what to do about it.
            if r.status != .failed, !r.dryRun { showFinished(r) }
            if !r.dryRun, !running.contains(where: { $0.commandID == r.commandID && !$0.dryRun }) {
                stage.ended(r.commandID, r.status == .failed ? .failed : r.status == .passedWithErrors ? .warned : r.status == .passed ? .done : .stopped)
            }
            refreshKeypadLights()
        case .stateChanged:
            refreshStreamDecks()
            refreshKeypadLights()
        }
    }

    /// Keypad backlights: keys with a trigger lit, the second colour flashing while their command runs and on for a
    /// few seconds after it fails, and both colours while a state rule lights the command's deck key.
    func refreshKeypadLights() {
        let triggers = library.triggers, runningIDs = Set(running.map(\.commandID))
        let failed: Set<String> = recentFailure.map { [$0.commandID] } ?? []
        guard !xkeys.devices.isEmpty else { return }
        let lit = XKeysLights.lit(library.decks.values.map(\.value), state: engine.state)
        for d in xkeys.devices {
            d.show(XKeysLights(model: d.model, bound: XKeysLights.bound(triggers, model: d.model), running: runningIDs, failed: failed, lit: lit))
        }
    }

    /// A run that just ended without failing, shown for a moment over whatever app is in front: many commands are over
    /// before their progress can be seen.
    var recentFinish: RunRecord?

    func showFinished(_ r: RunRecord) {
        recentFinish = r
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_400_000_000)
            if self.recentFinish?.id == r.id { self.recentFinish = nil }
        }
    }

    /// The last real run that failed, shown in the floating indicator for a few seconds over whatever app is in front.
    var recentFailure: RunRecord?

    /// Shows a failure over the DAW and on its deck keys, then clears both after 8 seconds unless the command ran again.
    func showFailure(_ r: RunRecord) {
        recentFailure = r
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 8_000_000_000)
            if self.recentFailure?.id == r.id { self.recentFailure = nil; self.refreshKeypadLights() }
            let latest = self.runs.first { $0.commandID == r.commandID }
            if latest?.id == r.id, !self.running.contains(where: { $0.commandID == r.commandID }) {
                self.engine.setState("command.\(r.commandID).failed", false)
            }
        }
    }

    // MARK: Feedback

    /// Gets the feedback window's contents ready. Call before opening it, so its picture shows the screen in question.
    func gatherFeedback(run: RunRecord? = nil, crash: CrashReport? = nil) {
        feedback.gather(from: self, run: run, crash: crash)
    }

    // MARK: Library edits

    func reload() {
        workspace.reload()
        editorTabs.prune(existing: Set(library.commands.keys))
        workspace.router.triggers = library.triggers
        libraryVersion += 1
        conflicts = ConflictDetector.scan(library.root)
        refreshStreamDecks()
        refreshKeypadLights()
        personalWatcher?.resync()
    }

    /// Reloads when files in the personal folder change outside the app.
    func startPersonalWatch() {
        guard personalWatcher == nil else { return }
        let w = FolderWatcher(root: library.personalURL, interval: 1.5)
        w.onChange = { [weak self] all in
            let changed = FolderWatcher.libraryChanges(all)
            guard !changed.isEmpty else { return }
            Task { @MainActor in
                guard let self else { return }
                self.reload()
                self.toast = FolderWatcher.describe(changed)
            }
        }
        w.start()
        personalWatcher = w
    }

    /// Each save says so by name, or with `saying` where it did more than save.
    func save(_ command: Command, layer: Layer = .personal, saying: String? = nil, _ kind: Reply.Kind = .done) {
        do {
            _ = try library.save(command, to: layer); drafts[command.id] = nil; reload(); afterTeamSave(layer)
            did(saying ?? "Saved \(command.name)", kind)
        } catch { toast = "Couldn't save: \(error.localizedDescription)" }
    }

    /// A deck with a key per command, paged with More when they don't fit, saved to your library and opened in the
    /// deck designer. Its size is the first Stream Deck's, else 3 × 5.
    func makeDeck(from commands: [Command], name: String, tag: String? = nil) {
        guard !commands.isEmpty else { return }
        let size = streamDecks.first.map { ($0.model.rows, $0.model.columns) } ?? (3, 5)
        let id = DeckGenerator.id(forTag: tag ?? name, taken: Set(library.decks.keys))
        let decks = DeckGenerator.decks(id: id, name: name, entries: DeckGenerator.entries(commands), rows: size.0, columns: size.1,
                                        app: DeckGenerator.sharedApp(commands))
        do {
            for d in decks { _ = try library.save(d, to: .personal) }
            reload()
            selectedDeckID = id
            screen = .decks
            did("Made \(name): \(commands.count) command\(commands.count == 1 ? "" : "s")" + (decks.count > 1 ? " on \(decks.count) pages" : ""), .added)
        } catch { toast = "Couldn't make the deck: \(error.localizedDescription)" }
    }

    func save(_ deck: Deck, layer: Layer = .personal, saying: String? = nil, _ kind: Reply.Kind = .done) {
        do { _ = try library.save(deck, to: layer); reload(); afterTeamSave(layer); did(saying ?? "Saved \(deck.name)", kind) } catch { toast = "Couldn't save: \(error.localizedDescription)" }
    }

    /// Pins a preset to the top of search and the menu bar. Pins are kept in your personal folder.
    func setPinned(_ ref: String, _ on: Bool) {
        do { try library.setPinned(ref, on); libraryVersion += 1; did(on ? "Pinned: shown first in search and the menu bar" : "Unpinned") } catch { toast = "Couldn't pin the preset: \(error.localizedDescription)" }
    }

    /// Your own presets on a pack or team command, kept beside it so updates don't wipe them.
    func saveMyPresets(_ presets: [CommandPreset], for commandID: String) {
        do { try library.saveMyPresets(presets, for: commandID); reload(); did("Saved your presets") } catch { toast = "Couldn't save presets: \(error.localizedDescription)" }
    }

    func saveTriggers(_ triggers: [Trigger], saying: String = "Saved the trigger", _ kind: Reply.Kind = .done) {
        do { try library.saveTriggers(triggers); reload(); did(saying, kind) } catch { toast = "Couldn't save triggers: \(error.localizedDescription)" }
    }

    func newCommand(kind: Command.Kind = .macro) -> Command {
        var c = Command(name: "New command", app: prefs.daws.first.flatMap(AppNames.bundleID(forName:)))
        if case .script = kind {
            c.kind = .script(source: "const daw = app(\"\(c.app ?? "com.avid.ProTools")\");\nawait daw.activate();\nlog.info(\"Hello\");\n")
        }
        save(c, saying: "Made \(c.name)", .added)
        selectedCommandID = c.id
        return c
    }

    /// A new script from a starting point, for your DAW, opened in the editor.
    func newCommand(from template: ScriptTemplate) -> Command {
        let c = template.make(app: prefs.daws.first.flatMap(AppNames.bundleID(forName:)))
        save(c, saying: "Made \(c.name)", .added)
        selectedCommandID = c.id
        return c
    }

    /// A new command from a starting point, for your DAW, opened in the editor.
    func newCommand(from template: CommandTemplate) -> Command {
        let c = template.make(app: prefs.daws.first.flatMap(AppNames.bundleID(forName:)))
        save(c, saying: "Made \(c.name)", .added)
        selectedCommandID = c.id
        return c
    }

    func delete(commandID: String) {
        let name = library.displayName(commandID) ?? "the command"
        do {
            try library.deleteCommand(commandID)
            drafts[commandID] = nil
            let next = editorTabs.close(commandID)
            if selectedCommandID == commandID { selectedCommandID = next }
            reload()
            did("Deleted \(name)", .removed)
        }
        catch { toast = "Couldn't delete: \(error.localizedDescription)" }
    }

    private func installStarterPacksIfNeeded() {
        guard !prefs.onboarded, library.packs.isEmpty else { return }
        // Starter packs ship in the app bundle; Setup lets people choose which to keep.
        _ = bundledPacks()
    }

    func bundledPacks() -> [URL] {
        guard let dir = Bundle.main.resourceURL?.appendingPathComponent("Packs") else { return [] }
        return ((try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []).filter { $0.hasDirectoryPath }
    }

    func installBundledPack(_ id: String) {
        guard let src = bundledPacks().first(where: { $0.lastPathComponent == id }) else { return }
        Task {
            do {
                let preview = try await PackIO.preview(src, library: library)
                try PackIO.install(preview, into: library)
                reload()
                did("Installed \(preview.manifest.name)", .added)
            } catch { toast = "Couldn't install \(id): \(error)" }
        }
    }

    // MARK: Surfaces

    func startSurfaceServer() {
        serverError = nil
        guard let web = Workspace.findSurfaceWebRoot() else { serverError = "The phone app files are missing from this build."; return }
        do {
            let port = try workspace.startSecureSurfaceServer(port: UInt16(prefs.surfacePort), webRoot: web)
            surfaceURL = "https://\(MachineName.network):\(port)"
        } catch {
            serverError = "\(error)"
            prefs.surfaceServerOn = false
        }
    }

    func stopSurfaceServer() {
        workspace.stopSurfaceServer()
        surfaceURL = nil
        pairingCode = nil
        connectedSurfaces = []
    }

    /// Where the Mac's own deck window loads the phone page, and the token it signs in with. The window pairs
    /// itself once, as "This Mac"; removing it from paired devices makes it pair again next time.
    func deckWindowAddress() throws -> (url: URL, token: String) {
        let port = try workspace.startLocalSurfaceListener(preferredPort: UInt16(clamping: prefs.surfacePort + 1))
        let key = "sf.deckWindowToken"
        var token = UserDefaults.standard.string(forKey: key)
        if workspace.pairing.device(forToken: token) == nil {
            token = workspace.pairing.pairLocal().token
            UserDefaults.standard.set(token, forKey: key)
        }
        // #mac tells the page it's this window: no Macs tab, and no pairing code.
        return (URL(string: "http://127.0.0.1:\(port)/#mac")!, token!)
    }

    func startPairing() {
        if !prefs.surfaceServerOn { prefs.surfaceServerOn = true }
        pairingCode = workspace.pairing.startPairing()
    }

    /// A link that opens one designed surface on a phone, pairing it first while a pairing code is showing.
    func surfaceLink(_ surfaceID: String) -> String? {
        guard let base = surfaceURL else { return nil }
        let id = surfaceID.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? surfaceID
        return pairingCode.map { "\(base)/#pair=\($0)&surface=\(id)\(certificatePart)" } ?? "\(base)/#surface=\(id)"
    }

    func save(_ surface: Surface, layer: Layer = .personal, saying: String? = nil, _ kind: Reply.Kind = .done) {
        do { _ = try library.save(surface, to: layer); reload(); afterTeamSave(layer); did(saying ?? "Saved \(surface.name)", kind) } catch { toast = "Couldn't save: \(error.localizedDescription)" }
    }

    var pairingURL: String? {
        guard let base = surfaceURL, let code = pairingCode else { return nil }
        return "\(base)/#pair=\(code)\(certificatePart)"
    }

    /// The certificate's fingerprint for the QR code. The iPhone and iPad app trusts only that certificate; the
    /// browser page ignores it.
    private var certificatePart: String {
        workspace.certificateFingerprint.map { "&\(RemoteService.certificateKey)=\($0)" } ?? ""
    }

    func revoke(_ device: PairedDevice) {
        workspace.pairing.revoke(device.id)
        workspace.server?.disconnect(deviceID: device.id)
        permissionsTick += 1
        did("\(device.name) can't connect any more", .removed)
    }

    func startOSC() {
        do { _ = try workspace.startOSC(port: UInt16(prefs.oscPort)) } catch { toast = "\(error)"; prefs.oscOn = false }
    }

    // MARK: Stream Deck

    private func streamDeckPressed(_ device: StreamDeckManager.Device, _ key: Int) {
        saw(.streamDeck)
        if var c = chooser, c.deviceID == device.id {
            let outcome = c.layout.press(key)
            chooser?.layout = c.layout
            switch outcome {
            case .chose(let answer)?: finishChooser(.success(answer))
            case .cancelled?: finishChooser(.failure(AutomationError.cancelledByUser))
            case nil: refreshStreamDecks()
            }
            return
        }
        guard let deckID = deckOnStreamDeck[device.id] ?? defaultDeck(for: device)?.id, let stored = library.deck(deckID) else { return }
        let state = engine.state
        let deck = stored.expanded(state: state)
        // Rows and columns stay put when the deck and the device are different widths.
        guard let pos = deck.position(forKey: key, deviceColumns: device.model.columns) else { return }
        if learning != nil { input(.streamDeck(deckID: deckID, position: pos)); return }
        if pos == stored.backPosition, let parent = stored.parentID { deckOnStreamDeck[device.id] = parent; refreshStreamDecks(); return }
        guard let b = deck.button(at: pos) else { return }
        if let sub = b.subDeckID { deckOnStreamDeck[device.id] = sub; refreshStreamDecks(); return }
        if let step = b.pageStep { engine.setState(stored.listPageKey, .number(Double(stored.listPage(after: step, state: state)))); return }
        if let c = b.commandID { run(c, trigger: "Stream Deck key \(key + 1)", inputs: b.inputs ?? [:]) }
        else { input(.streamDeck(deckID: deckID, position: pos)) }
    }

    /// The dial page each Stream Deck + shows, by device. Swiping the strip turns it.
    var dialPage: [String: Int] = [:]

    func dialPage(_ device: StreamDeckManager.Device, deck: Deck) -> Int {
        min(dialPage[device.id] ?? 0, deck.dialPageCount(dialCount: device.model.dials) - 1)
    }

    private func streamDeckDial(_ device: StreamDeckManager.Device, _ event: DialEvent) {
        saw(.streamDeck)
        guard let deckID = deckOnStreamDeck[device.id] ?? defaultDeck(for: device)?.id, let deck = library.deck(deckID) else { return }
        let page = dialPage(device, deck: deck)
        if case .swipe(let from, let to) = event {
            if let next = deck.dialPage(afterSwipeFrom: from, to: to, page: page, dialCount: device.model.dials) {
                dialPage[device.id] = next
                refreshStreamDecks()
            }
            return
        }
        guard let action = deck.action(for: event, dialCount: device.model.dials, stripWidth: device.model.touchStripSize?.width ?? 800,
                                       page: page) else { return }
        let engine = self.engine
        Task.detached {
            _ = await engine.run(commandID: action.commandRef, options: RunOptions(inputs: action.inputs, trigger: "Stream Deck \(action.description.lowercased())"))
        }
    }

    func rescanHardware() {
        streamDeck.stop()
        streamDeck.start()
    }

    /// Scan again: looks for Stream Decks, then says what it found, also when that's what was there before.
    func scanAgain() {
        rescanHardware()
        did("Looking for Stream Decks", .looking)
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            let n = self.streamDecks.count
            if n == 0 { self.did("No Stream Deck found", .looking) } else { self.did("Found \(n) Stream Deck\(n == 1 ? "" : "s")") }
        }
    }

    /// Starts listening for keyboard shortcuts again after a permission changed, and says how that went.
    func tryShortcutsAgain() {
        permissionsTick += 1
        startTriggers()
        if hotkeysActive { did("Keyboard shortcuts are on") }
        else { toast = "macOS still blocks keyboard shortcuts. Turn on Input Monitoring and Accessibility for \(AppInfo.displayName) in System Settings." }
    }

    func defaultDeck(for device: StreamDeckManager.Device) -> Deck? {
        if let pinned = prefs.streamDeckDecks[device.id].flatMap(library.deck) { return pinned }
        let all = library.decks.values.map(\.value)
        // Your DAW's main deck, or its deck this Stream Deck's size; then any deck this size, by name.
        let size = (rows: device.model.rows, columns: device.model.columns)
        for daw in prefs.daws { if let id = AppNames.bundleID(forName: daw), let d = GetStarted.deck(forApp: id, in: all, fitting: size) { return d } }
        let decks = all.filter { $0.parentID == nil }.sorted { $0.name < $1.name }
        return decks.first { $0.rows == size.rows && $0.columns == size.columns } ?? decks.first
    }

    /// The name to show for a Stream Deck: yours, else its model, numbered when two match.
    func name(of device: StreamDeckManager.Device) -> String {
        StreamDeckSetup.names(for: streamDecks.map { (id: $0.id, model: $0.model.name) }, custom: prefs.streamDeckNames)[device.id] ?? device.model.name
    }

    func setBrightness(_ percent: Int, for device: StreamDeckManager.Device) {
        prefs.streamDeckBrightness[device.id] = StreamDeckSetup.brightness(percent)
        device.setBrightness(StreamDeckSetup.brightness(percent))
    }

    /// Flashes a Stream Deck so you can tell which one it is.
    func identify(_ device: StreamDeckManager.Device) {
        did("Flashing \(name(of: device))")
        let steps = StreamDeckSetup.identifySteps(restoring: StreamDeckSetup.brightness(prefs.streamDeckBrightness[device.id]))
        Task { @MainActor in
            for level in steps { device.setBrightness(level); try? await Task.sleep(nanoseconds: 250_000_000) }
        }
    }

    /// For the Show deck step: shows a deck now (not each time it connects) on every Stream Deck and phone,
    /// or the one named as in Settings and Connections.
    func showDeck(_ ref: String, on device: String?) throws -> String {
        // A designed surface shows on phones only; Stream Decks keep their deck.
        if library.findDeck(ref) == nil, library.findSurface(ref) != nil { return try workspace.showOnPhones(ref, device: device) }
        guard let deck = library.findDeck(ref) else { throw AutomationError.invalidStep("There's no deck or surface called \"\(ref)\".") }
        var names = Dictionary(uniqueKeysWithValues: streamDecks.map { ($0.id, name(of: $0)) })
        for phone in workspace.server?.connectedDevices ?? [] { names["phone:" + phone.id] = phone.name }
        if names.isEmpty { return "No Stream Deck or phone is connected, so \(deck.name) wasn't shown." }
        let ids: [String]
        do { ids = try StreamDeckSetup.devices(named: device, in: names) }
        catch let e as StreamDeckChoiceError { throw AutomationError.invalidStep(e.description.replacingOccurrences(of: "No Stream Deck called", with: "No Stream Deck or phone called")) }
        let phones = Set(ids.filter { $0.hasPrefix("phone:") }.map { String($0.dropFirst(6)) })
        for id in ids where !id.hasPrefix("phone:") { deckOnStreamDeck[id] = deck.id }
        refreshStreamDecks()
        if !phones.isEmpty { workspace.server?.send(event: ["type": "showDeck", "deckID": .string(deck.id)], toDeviceIDs: phones) }
        return "Showed \(deck.name) on " + Set(ids.compactMap { names[$0] }).sorted().joined(separator: ", ")
    }

    /// Shows a deck on a Stream Deck now and each time it connects.
    func pin(_ deck: Deck, to device: StreamDeckManager.Device) {
        prefs.streamDeckDecks[device.id] = deck.id
        deckOnStreamDeck[device.id] = deck.id
        refreshStreamDecks()
        did("\(name(of: device)) now starts on \(deck.name)")
    }

    var elgatoAppRunning: Bool { !NSRunningApplication.runningApplications(withBundleIdentifier: StreamDeckSetup.elgatoBundleID).isEmpty }

    /// Running apps that may hold the Stream Decks: Elgato's app and SoundFlow.
    var streamDeckHolders: [StreamDeckSetup.Holder] {
        StreamDeckSetup.holders(running: NSWorkspace.shared.runningApplications.map { (bundleID: $0.bundleIdentifier, name: $0.localizedName) })
    }

    /// Quits Elgato's Stream Deck app so SonicFlow can use the devices, then looks for them again.
    func quitElgatoApp() { quitStreamDeckHolder("Elgato's Stream Deck app") }

    /// Quits a holder found by `streamDeckHolders`, then looks for the devices again.
    func quitStreamDeckHolder(_ name: String) {
        for app in NSWorkspace.shared.runningApplications
        where StreamDeckSetup.isHolder(name, bundleID: app.bundleIdentifier, appName: app.localizedName) { app.terminate() }
        did("Asked \(name) to quit", .stopped)
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            self.rescanHardware()
        }
    }

    // MARK: Choose on a Stream Deck

    struct ActiveChooser {
        var deviceID: String
        var layout: HardwareChooser
        var continuation: CheckedContinuation<String?, Error>
    }
    /// A Choose step waiting for a key on one Stream Deck. Its keys show the choices until then.
    @ObservationIgnored private var chooser: ActiveChooser?

    /// Shows the choices on the named Stream Deck, or the first one, and waits for a key. Nil when none is connected.
    func chooseOnStreamDeck(_ prompt: String, options: [String], device: String?) async throws -> String? {
        let names = Dictionary(uniqueKeysWithValues: streamDecks.filter(\.model.supportsImages).map { ($0.id, name(of: $0)) })
        guard !names.isEmpty else { return nil }
        let ids: [String]
        do { ids = try StreamDeckSetup.devices(named: device, in: names) }
        catch let e as StreamDeckChoiceError { throw AutomationError.invalidStep(e.description) }
        guard let id = ids.first, let d = streamDecks.first(where: { $0.id == id }) else { return nil }
        finishChooser(.failure(AutomationError.cancelledByUser))
        toast = "\(prompt): choose on \(names[id] ?? "the Stream Deck")"
        let layout = HardwareChooser(prompt: prompt, options: options, keyCount: d.model.keyCount)
        // Stopping the run (or the panic key) gives the keys back.
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { cont in
                chooser = ActiveChooser(deviceID: id, layout: layout, continuation: cont)
                refreshStreamDecks()
            }
        } onCancel: { [weak self] in
            Task { @MainActor in self?.finishChooser(.failure(AutomationError.stoppedByPanic)) }
        }
    }

    private func finishChooser(_ result: Result<String, Error>) {
        guard let c = chooser else { return }
        chooser = nil
        switch result {
        case .success(let s): c.continuation.resume(returning: s)
        case .failure(let e): c.continuation.resume(throwing: e)
        }
        refreshStreamDecks()
    }

    func refreshStreamDecks() {
        workspace.shownDeckIDs = Set(streamDecks.compactMap { deckOnStreamDeck[$0.id] ?? defaultDeck(for: $0)?.id })
        let state = engine.state
        for device in streamDecks where device.model.supportsImages {
            if let c = chooser, c.deviceID == device.id {
                stage.show((0..<device.model.keyCount).map { key in
                    guard let label = c.layout.label(at: key) else { return .empty }
                    let isOption: Bool = { if case .option = c.layout.key(at: key) { return true }; return false }()
                    return .init(label: label, background: isOption ? "#22252A" : "#33373D", textColor: isOption ? "#F2F3F4" : "#F2A93B")
                }, scene: "choose/\(c.layout.prompt)/\(c.layout.page)", iconBase: library.root, on: device)
                continue
            }
            guard let shown = (deckOnStreamDeck[device.id].flatMap(library.deck)) ?? defaultDeck(for: device) else { continue }
            let deck = shown.expanded(state: state)
            // Keys whose command comes from a trigger instead of the deck.
            var triggered: [Int: String] = [:]
            for t in library.triggers where t.enabled {
                if case .streamDeck(shown.id, let position) = t.input { triggered[position] = t.commandID }
            }
            stage.show((0..<device.model.keyCount).map { key in
                // The Back key is where the stored deck has it: a list's keys fill the other free keys.
                let position = deck.position(forKey: key, deviceColumns: device.model.columns)
                let b = position
                    .flatMap { $0 == shown.backPosition ? shown.hardwareButton(at: $0) : deck.button(at: $0) }?.resolved(with: state)
                guard let b else { return .empty }
                return .init(label: b.label, icon: b.icon, background: b.color, textColor: b.textColor,
                             commandID: b.commandID ?? position.flatMap { triggered[$0] })
            }, scene: "\(shown.id)/\(state[shown.listPageKey]?.intValue ?? 0)", iconBase: library.root, on: device)
            if device.model.touchStripSize != nil {
                let page = dialPage(device, deck: shown)
                stage.showStrip(dials: (0..<device.model.dials).map { deck.dial($0 + page * device.model.dials) },
                                page: page, pages: shown.dialPageCount(dialCount: device.model.dials), on: device)
            }
        }
    }

    /// Switching to another app always shows its deck. Within an app, the deck changes only when the focused
    /// window calls for a different one, so a deck picked by hand stays until then.
    private func frontmostChanged(_ bundleID: String?, windowOnly: Bool = false) {
        // Phones put the decks of the app being worked in first; SonicFlow and apps without decks leave it as it was.
        if !windowOnly, let id = AppFamily.canonical(optional: bundleID), id != workspace.workingApp,
           library.decks.values.contains(where: { $0.value.app == id && $0.value.parentID == nil }) {
            workspace.workingApp = id
            workspace.server?.broadcastSnapshot()
        }
        let phones = (workspace.server?.connectedDevices ?? []).map(\.id)
        guard prefs.switchDecksWithApp, !streamDecks.isEmpty || !phones.isEmpty else { return }
        let ctx = Frontmost.context()
        guard let deck = Deck.forContext(library.decks.values.map(\.value), bundleID: ctx.bundleID ?? bundleID, windowTitle: ctx.windowTitle,
                                         windowOnly: windowOnly) else { return }
        if windowOnly && deck.id == lastAutoDeckID { return }
        lastAutoDeckID = deck.id
        for d in streamDecks { deckOnStreamDeck[d.id] = deck.id }
        refreshStreamDecks()
        // Phones follow too, unless they're on a designed surface, which stays until changed by hand.
        if !phones.isEmpty { workspace.server?.send(event: ["type": "showDeck", "deckID": .string(deck.id), "follow": .bool(true)], toDeviceIDs: Set(phones)) }
    }

    // MARK: Sync

    func startSync() {
        guard let team = library.teams.first else { syncStatus = .off; return }
        let folder = library.url(for: .team(team.name))
        watcher = FolderWatcher(root: folder)
        watcher?.onChange = { [weak self] _ in Task { @MainActor in self?.reload() } }
        watcher?.start()
        syncTimer?.invalidate()
        if team.method == .git {
            syncTimer = Timer.scheduledTimer(withTimeInterval: TimeInterval(max(1, prefs.syncPullMinutes) * 60), repeats: true) { [weak self] _ in
                Task { @MainActor in self?.syncNow() }
            }
            syncNow()
        } else {
            syncStatus = watcher?.isReachable == true ? .synced(Date()) : .offline("The shared folder isn't reachable.")
        }
        conflicts = ConflictDetector.scan(library.root)
    }

    /// `asked` when a person pressed Sync now: then it says how it went. The timer's own syncs stay quiet.
    func syncNow(asked: Bool = false) {
        guard let team = library.teams.first else { return }
        let folder = library.url(for: .team(team.name))
        if team.method != .git {
            syncStatus = FileManager.default.fileExists(atPath: folder.path) ? .synced(Date()) : .offline("The shared folder isn't reachable.")
            if asked { saySync() }
            return
        }
        if asked { did("Syncing with \(team.name)", .looking) }
        syncStatus = .syncing
        let git = GitSync(repo: folder, branch: team.gitBranch ?? "main", author: prefs.userName, macName: library.macName)
        Task.detached {
            let result: SyncStatus
            do { _ = try git.sync(); result = .synced(Date()) }
            catch GitSync.GitError.offline(let why) { result = .offline(why) }
            catch { result = .error("\(error.localizedDescription)") }
            await MainActor.run {
                self.syncStatus = result
                self.reload()
                if asked { self.saySync() }
            }
        }
    }

    private func saySync() {
        switch syncStatus {
        case .offline(let why), .error(let why): toast = "Couldn't sync: \(why)"
        default: did(syncStatus.label)
        }
    }

    private func afterTeamSave(_ layer: Layer) {
        if case .team = layer, prefs.pushOnSave { syncNow() }
    }

    // MARK: Preferences

    private func applyPreferences(old: Preferences) {
        if prefs.surfaceServerOn != old.surfaceServerOn {
            prefs.surfaceServerOn ? startSurfaceServer() : stopSurfaceServer()
            // A server that can't start switches itself off again, which comes through here too.
            if let serverError { toast = serverError }
            else if prefs.surfaceServerOn { did("Phones and tablets can connect") }
            else { did("Stopped sharing with phones and tablets", .off) }
        }
        if prefs.oscOn != old.oscOn || prefs.oscPort != old.oscPort {
            prefs.oscOn ? startOSC() : workspace.stopOSC()
            if prefs.oscOn != old.oscOn { prefs.oscOn ? did("Listening for OSC on port \(prefs.oscPort)") : did("Stopped listening for OSC", .off) }
        }
        if prefs.onboarded, prefs.typed != old.typed { settingTyped() }
        if prefs.userName != old.userName { library.author = prefs.userName }
        if prefs.roomName != old.roomName { workspace.roomName = prefs.roomName.isEmpty ? nil : prefs.roomName; workspace.server?.broadcastSnapshot() }
        if prefs.themeID != old.themeID { workspace.surfaceThemeID = prefs.themeID; workspace.server?.broadcastSnapshot() }
    }
}

extension Notification.Name {
    static let showPalette = Notification.Name("showPalette")
}

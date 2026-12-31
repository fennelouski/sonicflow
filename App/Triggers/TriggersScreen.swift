import Actions
import SwiftUI
import AppKit
import Engine
import Triggers

/// Every input that runs a command on this Mac: keys, MIDI, OSC, Stream Deck and phone buttons.
/// Triggers are per Mac and never sync, since hardware differs by room.
struct TriggersScreen: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p
    @State private var triggers: [Trigger] = []
    @State private var editing: Trigger?
    @State private var filter = ""
    @State private var showingMap = false
    @State private var listenFirst = false

    var body: some View {
        let _ = model.libraryVersion
        let conflicts = ConflictChecker.conflicts(in: triggers)
        Page(eyebrow: nil, title: "Triggers", art: .bolt, subtitle: Screen.triggers.purpose) {
            PBTextField("Filter", text: $filter).named("Filter triggers").frame(width: 200)
            Button("Keyboard map") { showingMap = true }.buttonStyle(.pb)
            Button("Learn") { learn() }.buttonStyle(.pb).disabled(model.learning != nil)
            Button("Add trigger") { addTrigger() }
                .buttonStyle(.pbPrimary)
        } content: {
            if model.learning != nil {
                Card(highlight: p.accent) {
                    HStack {
                        ProgressView().controlSize(.small)
                        Text("Press a key combination, a MIDI pad, a Stream Deck key, an X-keys key or pedal, or a phone button.").font(p.ui(14)).foregroundStyle(p.text)
                        Spacer()
                        Button("Cancel") { model.learning = nil }.buttonStyle(.pbSmall)
                    }
                }
            }
            if !model.hotkeysActive {
                Card(highlight: p.accent) {
                    HStack(spacing: 12) {
                        IconTile(symbol: "keyboard")
                        Text("Keyboard triggers need Input Monitoring and Accessibility permission.").font(p.ui(14)).foregroundStyle(p.text)
                        Spacer()
                        Button("Allow") { model.ask(for: .inputMonitoring); model.ask(for: .accessibility) }.buttonStyle(.pbSmall)
                        Button("Try again") { model.tryShortcutsAgain() }.buttonStyle(.pbSmall)
                    }
                }
            }
            // What to do first comes first; with triggers of your own, packs' suggestions go above them.
            if !triggers.isEmpty { shortcutSets }
            if triggers.isEmpty {
                EmptyState(art: .bolt, title: "No triggers yet", text: "Press Learn, then touch the key, pad or pedal you want to use. Or add one by hand.") {
                    Button("Learn a key") { learn() }.buttonStyle(.pbPrimary).disabled(model.learning != nil)
                }
                shortcutSets
            } else {
                table(conflicts)
            }
            Muted("Triggers stay on this Mac. If two triggers share an input, the one scoped to the front app or window wins.", size: 13)
        }
        .onAppear { triggers = model.library.triggers; pickUpLearned() }
        .onChange(of: model.libraryVersion) { triggers = model.library.triggers }
        .sheet(isPresented: $showingMap) {
            KeyboardMapSheet(triggers: model.workspace.router.triggers) { t in
                showingMap = false
                if let t, triggers.contains(where: { $0.id == t.id }) { editing = t }
            }
            .environment(\.palette, p)
        }
        .sheet(item: $editing) { t in
            TriggerEditor(trigger: t, isNew: !triggers.contains { $0.id == t.id }, listenFirst: listenFirst) { saved in
                let isNew = !triggers.contains { $0.id == t.id }
                if let saved {
                    if let i = triggers.firstIndex(where: { $0.id == saved.id }) { triggers[i] = saved } else { triggers.append(saved) }
                } else {
                    triggers.removeAll { $0.id == t.id }
                }
                if saved == nil { model.saveTriggers(triggers, saying: "Deleted the trigger", .removed) }
                else { model.saveTriggers(triggers, saying: isNew ? "Added the trigger" : "Saved the trigger", isNew ? .added : .done) }
            }
        }
    }

    /// Installed packs that suggest shortcuts. Each set is off until turned on here.
    @ViewBuilder var shortcutSets: some View {
        let packs = model.library.packs.values.map(\.manifest).filter { !($0.shortcuts ?? []).isEmpty }.sorted { $0.name < $1.name }
        if !packs.isEmpty {
            Card {
                SectionTitle("Shortcuts from packs", art: .package)
                ForEach(packs, id: \.id) { pack in
                    let on = ShortcutSets.isOn(pack, in: triggers)
                    let review = ShortcutSets.review(pack, against: triggers)
                    Row(divider: pack.id != packs.first?.id) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(pack.name).font(p.ui(14, .semibold)).foregroundStyle(p.text)
                            FlowRows(spacing: 10) {
                                ForEach(Array(review.enumerated()), id: \.offset) { _, r in
                                    HStack(spacing: 5) {
                                        KeyCap(r.shortcut.key)
                                        Muted(model.library.displayName(r.shortcut.commandID) ?? r.shortcut.commandID, size: 12)
                                    }.accessibilityElement(children: .combine)
                                }
                            }.padding(.vertical, 2)
                            ForEach(Array(review.enumerated()).filter { $0.element.problem != nil || $0.element.warning != nil }, id: \.offset) { _, r in
                                Text("\(r.shortcut.key): \(r.problem ?? r.warning ?? "")").font(p.ui(12)).foregroundStyle(r.problem != nil ? p.error : p.muted)
                            }
                        }
                        Spacer()
                        if on {
                            Tag("On", .ok)
                            Button("Turn off") { triggers = ShortcutSets.turnOff(pack, in: triggers); model.saveTriggers(triggers, saying: "\(pack.name)'s shortcuts are off", .off) }.buttonStyle(.pbSmall)
                        } else {
                            Button("Turn on") { triggers = ShortcutSets.turnOn(pack, in: triggers); model.saveTriggers(triggers, saying: "\(pack.name)'s shortcuts are on") }.buttonStyle(.pb)
                        }
                    }
                }
                Muted("Turning a set on adds its shortcuts as triggers you can change or delete. Shortcuts you already use are skipped.", size: 12)
            }
        }
    }

    func table(_ conflicts: [TriggerConflict]) -> some View {
        let shown = triggers.filter { t in
            filter.isEmpty || t.input.displayName.localizedCaseInsensitiveContains(filter) || commandName(t).localizedCaseInsensitiveContains(filter)
        }
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                GroupLabel("On").frame(width: 30, alignment: .leading)
                GroupLabel("Input").frame(width: 220, alignment: .leading)
                GroupLabel("Runs").frame(maxWidth: .infinity, alignment: .leading)
                GroupLabel("Where").frame(width: 180, alignment: .leading)
                Spacer().frame(width: 60)
            }.padding(.bottom, 8)
            if shown.isEmpty {
                EmptyRow(.search, "Nothing matches.")
            }
            ForEach(shown) { t in
                let mine = conflicts.filter { $0.triggerID == t.id }
                Row {
                    Toggle("", isOn: Binding(get: { t.enabled }, set: { on in
                        if let i = triggers.firstIndex(where: { $0.id == t.id }) { triggers[i].enabled = on; model.saveTriggers(triggers, saying: "\(t.input.displayName) is \(on ? "on" : "off")", on ? .done : .off) }
                    })).labelsHidden().toggleStyle(.pbCheck).frame(width: 30, alignment: .leading)
                    HStack(spacing: 6) {
                        Tag(t.input.kindName)
                        Text(t.input.displayName).font(p.mono(13)).foregroundStyle(p.text).lineLimit(1)
                    }.frame(width: 220, alignment: .leading)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(commandName(t)).font(p.ui(14)).foregroundStyle(model.library.resolves(t.commandID) ? p.text : p.error)
                        ForEach(mine) { c in Text(c.message).font(p.ui(12)).foregroundStyle(p.accent) }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                    Text(t.scope.displayName).font(p.ui(13)).foregroundStyle(p.muted).frame(width: 180, alignment: .leading)
                    Button("Edit") { editing = t }.buttonStyle(.pbSmall).frame(width: 60)
                }
                .opacity(t.enabled ? 1 : 0.55)
            }
        }
    }

    func commandName(_ t: Trigger) -> String {
        model.library.displayName(t.commandID) ?? (t.commandID.isEmpty ? "No command" : "Missing command \(t.commandID)")
    }

    /// A new trigger listens for its key, pad or button straight away, and runs the command you were
    /// looking at, if any, in that command's app.
    func addTrigger() {
        let id = model.selectedCommandID ?? ""
        listenFirst = true
        editing = Trigger(input: .hotkey(KeyChord(parsing: "ctrl+opt+1")!), commandID: id,
                          scope: TriggerDefaults.scope(forCommandApp: model.library.command(id)?.app))
    }

    func learn() {
        listenFirst = false
        model.learning = { input in
            let id = model.selectedCommandID ?? model.library.sortedCommands.first?.id ?? ""
            editing = Trigger(input: input, commandID: id, scope: TriggerDefaults.scope(forCommandApp: model.library.command(id)?.app))
            model.lastLearned = nil
        }
    }

    /// Connections' "Add" for MIDI learns there and lands here.
    func pickUpLearned() {
        if let input = model.lastLearned {
            model.lastLearned = nil
            listenFirst = false
            let id = model.selectedCommandID ?? model.library.sortedCommands.first?.id ?? ""
            editing = Trigger(input: input, commandID: id, scope: TriggerDefaults.scope(forCommandApp: model.library.command(id)?.app))
        }
    }
}

struct TriggerEditor: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p
    @Environment(\.dismiss) var dismiss
    @State var trigger: Trigger
    let isNew: Bool
    var listenFirst = false
    var done: (Trigger?) -> Void

    enum When: String, CaseIterable { case input = "Key, pad or button", app = "App or window", device = "Wake or device", file = "New file", schedule = "Time" }
    enum ScopeKind: String, CaseIterable { case global = "All apps", app = "One app", window = "One window" }

    @State private var oscAddress = "/sonicflow/1"
    @State private var scopeApp = ""
    @State private var windowPattern = ""
    @State private var listening = false
    @State private var scheduleText = "every day 02:00"

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            PageTitle(eyebrow: "Trigger", title: isNew ? "New trigger" : "Edit trigger")
            FieldLabel("When")
            ChoiceRow(options: When.allCases, selection: Binding(get: { when }, set: { setWhen($0) })) { $0.rawValue }
            switch when {
            case .input: inputSection
            case .app: appEventSection
            case .device: systemSection
            case .file: fileSection
            case .schedule: scheduleSection
            }
            FieldLabel("Runs")
            CommandPicker(commandID: Binding(get: { trigger.commandID.isEmpty ? nil : trigger.commandID }, set: { chooseCommand($0 ?? "") }))
            if !trigger.input.isEvent {
            FieldLabel("Where")
            ChoiceRow(options: ScopeKind.allCases, selection: Binding(get: { scopeKind }, set: { setScope($0) })) { $0.rawValue }
            if scopeKind != .global {
                AppField(value: Binding(get: { scopeApp }, set: { scopeApp = $0; setScope(scopeKind) }), placeholder: "com.avid.ProTools")
            }
            if scopeKind == .window {
                PBTextField("Window title, * matches anything: Mix: *", text: Binding(get: { windowPattern }, set: { windowPattern = $0; setScope(.window) })).named("Window title")
            }
            }
            let warnings = ConflictChecker.conflicts(in: model.library.triggers.filter { $0.id != trigger.id } + [trigger]).filter { $0.triggerID == trigger.id }
            ForEach(warnings) { w in Text(w.message).font(p.ui(13)).foregroundStyle(p.accent) }
            HStack {
                if !isNew { Button("Delete", role: .destructive) { done(nil); dismiss() }.buttonStyle(.pb) }
                Spacer()
                Button("Cancel") { model.learning = nil; dismiss() }.buttonStyle(.pb)
                Button("Save") { model.learning = nil; done(trigger); dismiss() }.buttonStyle(.pbPrimary).disabled(trigger.commandID.isEmpty)
            }
        }
        .padding(28).frame(width: 560).background(p.background)
        .onAppear {
            if isNew && listenFirst { learn() }
            if case .osc(let a) = trigger.input { oscAddress = a }
            if case .schedule(let sch) = trigger.input { scheduleText = sch.text }
            switch trigger.scope {
            case .global: break
            case .app(let b): scopeApp = b
            case .window(let b, let pat): scopeApp = b; windowPattern = pat
            }
        }
    }

    var inputSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                if listening {
                    ProgressView().controlSize(.small)
                    Text("Press a key, pad or button").font(p.ui(14)).foregroundStyle(p.text)
                } else {
                    Tag(trigger.input.kindName)
                    Text(trigger.input.displayName).font(p.mono(14)).foregroundStyle(p.text)
                }
                Spacer()
                Button(listening ? "Listening…" : "Learn") { learn() }.buttonStyle(.pbSmall).disabled(listening)
            }
            HStack {
                Text("Or type a shortcut").font(p.ui(13)).foregroundStyle(p.muted)
                KeyRecorder(value: Binding(get: { if case .hotkey(let k) = trigger.input { return k.description } else { return "" } },
                                           set: { if let k = KeyChord(parsing: $0) { trigger.input = .hotkey(k) } }))
            }
            HStack {
                Text("Or an OSC address").font(p.ui(13)).foregroundStyle(p.muted)
                PBTextField("/sonicflow/1", text: $oscAddress, mono: true).named("OSC address")
                Button("Use") { trigger.input = .osc(address: oscAddress) }.buttonStyle(.pbSmall)
            }
            if let m = midiInput { midiOptions(m) }
            if case .hotkey(let k) = trigger.input, TypingGuard.isTypingKey(k) {
                Toggle("Fire while typing in a text field", isOn: Binding(get: { trigger.firesWhileTyping == true },
                                                                          set: { trigger.firesWhileTyping = $0 ? true : nil }))
                    .toggleStyle(.pbCheck)
                Muted("\(k.display) types or moves the cursor, so in a search box, a name field or any other text field it types as usual and the command doesn't run. Turn this on to run the command there too.", size: 12)
            }
        }
    }

    var appEvent: AppEventInput {
        if case .appEvent(let e) = trigger.input { return e }
        return AppEventInput(kind: .launched, bundleID: "")
    }

    var appEventSection: some View {
        let e = appEvent
        return VStack(alignment: .leading, spacing: 10) {
            AppField(value: Binding(get: { e.bundleID }, set: { var n = e; n.bundleID = $0; trigger.input = .appEvent(n) }), placeholder: "com.avid.ProTools")
            ChoiceRow(options: AppEventInput.Kind.allCases, selection: Binding(get: { e.kind }, set: { var n = e; n.kind = $0; trigger.input = .appEvent(n) })) { $0.display.prefix(1).uppercased() + $0.display.dropFirst() }
            if e.kind.isWindow {
                PBTextField("Window title, * matches anything: Bounce*", text: Binding(get: { e.titlePattern ?? "" }, set: { var n = e; n.titlePattern = $0.isEmpty ? nil : $0; trigger.input = .appEvent(n) })).named("Window title")
                Muted("Window events need Accessibility permission. SonicFlow checks the app's windows once a second.", size: 12)
            }
        }
    }

    var systemEvent: SystemEventInput {
        if case .system(let e) = trigger.input { return e }
        return SystemEventInput(kind: .deviceConnected, device: .streamDeck)
    }

    /// Names connected right now, by kind, to pick a name pattern from.
    func connectedNames(_ device: SystemEventInput.Device) -> [String] {
        let decks = model.streamDecks.map(\.model.name), midi = model.midiDevices
        let phones = (model.workspace.server?.connectedDevices ?? []).map(\.name)
        switch device {
        // Serial numbers too, to pick one of two identical Stream Decks.
        case .streamDeck: return Array(Set(decks)).sorted() + (Set(decks).count < decks.count ? model.streamDecks.map(\.id) : [])
        case .midi: return midi
        case .phone: return phones
        case .keypad: return Array(Set(model.keypads)).sorted()
        case .any: return Array(Set(decks + midi + phones + model.keypads)).sorted()
        }
    }

    var systemSection: some View {
        let e = systemEvent
        let set: (SystemEventInput) -> Void = { trigger.input = .system($0) }
        return VStack(alignment: .leading, spacing: 10) {
            ChoiceRow(options: SystemEventInput.Kind.allCases, selection: Binding(get: { e.kind }, set: { var n = e; n.kind = $0; set(n) })) { $0.display }
            if e.kind.isDevice {
                ChoiceRow(options: SystemEventInput.Device.allCases, selection: Binding(get: { e.device }, set: { var n = e; n.device = $0; set(n) })) { $0.display }
                PBTextField("Name, * matches anything: Stream Deck XL*", text: Binding(get: { e.namePattern ?? "" }, set: { var n = e; n.namePattern = $0.isEmpty ? nil : $0; set(n) })).named("Device name")
                let names = connectedNames(e.device)
                if !names.isEmpty {
                    HStack(spacing: 6) {
                        Text("Connected now").font(p.ui(12)).foregroundStyle(p.muted)
                        ForEach(names.prefix(6), id: \.self) { n in
                            Button { var x = e; x.namePattern = n; set(x) } label: { Tag(n, e.namePattern == n ? .accent : .plain) }.buttonStyle(.pbPlain)
                        }
                    }
                }
                Muted("Stream Decks go by model name or serial number, MIDI devices by the name macOS gives them, phones and tablets by the name they were paired with. The command gets the name as {{triggerDevice}}. Devices already connected when SonicFlow opens don't count as connecting.", size: 12)
            } else {
                Muted("Runs each time this Mac wakes from sleep, such as to put your decks back or reopen a session. Schedules missed while it slept are handled on their own.", size: 12)
            }
        }
    }

    var fileInput: FileArrivalInput {
        if case .fileAdded(let f) = trigger.input { return f }
        return FileArrivalInput(folder: "~/Music/Bounces", pattern: "*.wav")
    }

    var fileSection: some View {
        let f = fileInput
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                PBTextField("~/Music/Bounces", text: Binding(get: { f.folder }, set: { var n = f; n.folder = $0; trigger.input = .fileAdded(n) }), mono: true).named("Folder")
                Button("Choose…") {
                    let panel = NSOpenPanel(); panel.canChooseFiles = false; panel.canChooseDirectories = true
                    if panel.runModal() == .OK, let url = panel.url { var n = f; n.folder = url.path; trigger.input = .fileAdded(n) }
                }.buttonStyle(.pbSmall)
            }
            HStack {
                Text("Files named").font(p.ui(13)).foregroundStyle(p.muted)
                PBTextField("*.wav", text: Binding(get: { f.pattern }, set: { var n = f; n.pattern = $0.isEmpty ? "*" : $0; trigger.input = .fileAdded(n) }), mono: true).named("File names").frame(width: 160)
            }
            Muted("Runs once the file stops growing, so a bounce in progress doesn't count. The command gets the file's path as {{triggerFile}}.", size: 12)
        }
    }

    var scheduleSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            PBTextField("every day 02:00", text: Binding(get: { scheduleText }, set: { t in
                scheduleText = t
                if let sch = Schedule(parsing: t) { trigger.input = .schedule(sch) }
            }), mono: true).named("Schedule")
            if let sch = Schedule(parsing: scheduleText) {
                Text(sch.display).font(p.ui(13)).foregroundStyle(p.ok)
            } else {
                Text("Try \"every day 02:00\", \"weekdays 9:30\", \"mon,thu 21:00\" or \"2026-12-24 03:00\".").font(p.ui(13)).foregroundStyle(p.error)
            }
            Muted("Runs while SonicFlow is open. A time missed by more than 15 minutes, say while the Mac slept, is skipped and you're told.", size: 12)
        }
    }

    var when: When {
        switch trigger.input {
        case .appEvent: return .app
        case .system: return .device
        case .fileAdded: return .file
        case .schedule: return .schedule
        default: return .input
        }
    }

    func setWhen(_ w: When) {
        guard w != when else { return }
        switch w {
        case .input: trigger.input = .hotkey(KeyChord(parsing: "ctrl+opt+1")!)
        case .app: trigger.input = .appEvent(AppEventInput(kind: .launched, bundleID: model.prefs.daws.first.flatMap(AppNames.bundleID(forName:)) ?? ""))
        case .device: trigger.input = .system(systemEvent)
        case .file: trigger.input = .fileAdded(fileInput)
        case .schedule: trigger.input = .schedule(Schedule(parsing: scheduleText) ?? Schedule())
        }
        if trigger.input.isEvent { trigger.scope = .global }
    }

    var midiInput: MIDIInput? {
        if case .midi(let m) = trigger.input { return m }
        return nil
    }

    func midiOptions(_ m: MIDIInput) -> some View {
        let set: (MIDIInput) -> Void = { trigger.input = .midi($0) }
        // Endless encoders send CCs; notes can be pressed, released or read as a value.
        let modes = MIDIInput.Mode.allCases.filter { m.kind == .cc || $0 != .relative }
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Channel").font(p.ui(13)).foregroundStyle(p.muted)
                Picker("", selection: Binding(get: { m.channel ?? 0 }, set: { var c = m; c.channel = $0 == 0 ? nil : $0; set(c) })) {
                    Text("Any").tag(0)
                    ForEach(1...16, id: \.self) { Text("\($0)").tag($0) }
                }.labelsHidden().frame(width: 80)
                Toggle("Only from \(m.source ?? "any controller")", isOn: Binding(get: { m.source != nil }, set: { if !$0 { var c = m; c.source = nil; set(c) } }))
                    .toggleStyle(.pbCheck).disabled(m.source == nil)
            }
            if m.kind != .programChange {
                ChoiceRow(options: modes, selection: Binding(get: { m.effectiveMode }, set: { var c = m; c.mode = $0 == .press ? nil : $0; set(c) })) { $0.display }
                switch m.effectiveMode {
                case .press: Muted("Runs when the pad or button goes down.", size: 12)
                case .release: Muted("Runs when it's let go: a note-off, or a CC back to zero. Pair it with a Press trigger on the same pad for hold-to-talk.", size: 12)
                case .value: Muted("Runs as the fader or knob moves, at most 20 times a second, with the latest position as {{midiValue}} (0 to 127) and {{midiValue01}} (0 to 1).", size: 12)
                case .relative:
                    HStack {
                        Text("Sends").font(p.ui(13)).foregroundStyle(p.muted)
                        ChoiceRow(options: MIDIInput.Encoding.allCases, selection: Binding(get: { m.encoding ?? .twosComplement }, set: { var c = m; c.encoding = $0; set(c) })) { $0.display }
                    }
                    HStack {
                        Text("Turning left runs").font(p.ui(13)).foregroundStyle(p.muted)
                        CommandPicker(commandID: Binding(get: { trigger.leftCommandID }, set: { trigger.leftCommandID = $0 }))
                    }
                    Muted("Turns pass {{dialSteps}} and {{dialDelta}} (negative to the left), like a Stream Deck dial; quick turns are added up, not dropped. Without a left command, every turn runs the command below. If turning right counts as left, try another Sends setting: your controller's manual may call it relative 1, 2 or 3.", size: 12)
                }
            }
        }
    }

    var scopeKind: ScopeKind {
        switch trigger.scope { case .global: return .global; case .app: return .app; case .window: return .window }
    }

    func setScope(_ k: ScopeKind) {
        switch k {
        case .global: trigger.scope = .global
        case .app: trigger.scope = .app(bundleID: scopeApp.isEmpty ? (model.prefs.daws.first.flatMap(AppNames.bundleID(forName:)) ?? "") : scopeApp)
            if case .app(let b) = trigger.scope { scopeApp = b }
        case .window: trigger.scope = .window(bundleID: scopeApp, titlePattern: windowPattern.isEmpty ? "*" : windowPattern)
        }
    }

    /// While Where is still the default, it follows the command to its app.
    func chooseCommand(_ id: String) {
        let before = model.library.command(trigger.commandID)?.app
        trigger.commandID = id
        guard isNew, TriggerDefaults.shouldFollow(trigger.scope, previousCommandApp: before) else { return }
        trigger.scope = TriggerDefaults.scope(forCommandApp: model.library.command(id)?.app)
        if case .app(let b) = trigger.scope { scopeApp = b }
    }

    func learn() {
        listening = true
        model.learning = { input in
            trigger.input = input
            listening = false
        }
    }
}


/// Your keyboard shortcuts drawn on a Mac keyboard, one set of modifier keys at a time, for all apps or one.
/// Keys used twice are marked, and clicking a key opens its trigger.
struct KeyboardMapSheet: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p
    var triggers: [Trigger]
    var done: (Trigger?) -> Void
    @State private var app: String = ""
    @State private var mods: Set<KeyChord.Modifier> = [.ctrl]
    @State private var query = ""

    var apps: [String] {
        Set(triggers.compactMap { t -> String? in
            switch t.scope { case .global: return nil; case .app(let b), .window(let b, _): return b }
        }).sorted { AppNames.display($0) < AppNames.display($1) }
    }

    var body: some View {
        let appID = app.isEmpty ? nil : app
        let sets = KeyboardMap.modifierSets(triggers, app: appID)
        let uses = KeyboardMap.uses(triggers, modifiers: mods, app: appID)
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                SectionTitle("Keyboard map", art: .keyboard)
                Spacer()
                PBTextField("Which key runs…", text: $query).named("Which key runs").frame(width: 220)
                    .accessibilityLabel("Find a shortcut by command name or key")
                Picker("App", selection: $app) {
                    Text("All apps").tag("")
                    ForEach(apps, id: \.self) { Text(AppNames.display($0)).tag($0) }
                }.frame(width: 220)
            }
            if !query.trimmingCharacters(in: .whitespaces).isEmpty {
                let found = KeyboardMap.search(triggers, for: query, app: appID) { model.library.displayName($0) }
                VStack(alignment: .leading, spacing: 4) {
                    if found.isEmpty { Muted("No shortcut runs a command matching \u{201C}\(query)\u{201D}.", size: 13) }
                    ForEach(found.prefix(8), id: \.trigger.id) { item in
                        HStack {
                            Button(item.chord.display) { mods = item.chord.modifiers }
                                .buttonStyle(.pbPlain).font(p.mono(13)).foregroundStyle(p.accent).frame(width: 110, alignment: .leading)
                                .help("Show these modifier keys on the map")
                            Text(model.library.displayName(item.trigger.commandID) ?? item.trigger.commandID).font(p.ui(13)).foregroundStyle(p.text)
                            Spacer()
                            Button("Edit") { done(item.trigger) }.buttonStyle(.pbSmall)
                        }
                    }
                }
            }
            HStack(spacing: 6) {
                ForEach(Array(Set(sets + [[.ctrl], [.ctrl, .opt], [.cmd, .ctrl]]).sorted { KeyboardMap.name($0) < KeyboardMap.name($1) }), id: \.self) { m in
                    Button(KeyboardMap.name(m)) { mods = m }.buttonStyle(m == mods ? .pbPrimary : .pbSmall)
                }
            }
            VStack(alignment: .leading, spacing: 6) {
                ForEach(KeyboardMap.rows, id: \.self) { row in
                    HStack(spacing: 6) { ForEach(row, id: \.self) { key in keyCap(key, uses[key] ?? []) } }
                }
            }
            HStack(alignment: .top, spacing: 6) {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(KeyboardMap.keypad, id: \.self) { row in
                        HStack(spacing: 6) { ForEach(row, id: \.self) { key in keyCap(key, uses[key] ?? []) } }
                    }
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 4) {
                    let off = KeyboardMap.offMap(triggers, app: appID).filter { $0.chord.modifiers == mods }
                    ForEach(off, id: \.trigger.id) { item in
                        Text("\(item.chord.display): \(model.library.displayName(item.trigger.commandID) ?? item.trigger.commandID)").font(p.ui(12)).foregroundStyle(p.muted)
                    }
                    Muted(app.isEmpty ? "Showing shortcuts for every app." : "Showing shortcuts that work in \(AppNames.display(app)), including ones that work everywhere.", size: 12)
                    Muted("Red: two shortcuts on the same key in the same place, so only one runs. Dashed: an app's or window's shortcut takes over from a wider one there. \"pack\": from a pack's shortcut set. Hover over a key for details.", size: 12)
                }
            }
            HStack { Spacer(); Button("Done") { done(nil) }.buttonStyle(.pb) }
        }
        .padding(20)
        .frame(minWidth: 860)
        .background(p.background)
    }

    func keyCap(_ key: String, _ used: [Trigger]) -> some View {
        let wide: CGFloat = key == "space" ? 240 : ["return", "tab", "delete", "escape"].contains(key) ? 72 : 52
        let status = KeyboardMap.status(used)
        // The one that runs in the app shown, or the first when every app is shown.
        let shown = used.max { $0.scope.specificity < $1.scope.specificity }
        let name = shown.map { model.library.displayName($0.commandID) ?? $0.commandID }
        let fromPack = used.contains { KeyboardMap.pack(of: $0) != nil }
        let stroke: Color = status == .clash ? p.error : status == .free ? p.border : p.accent
        return Button { done(shown) } label: {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 3) {
                    Text(KeyboardMap.label(key)).font(p.mono(11)).foregroundStyle(used.isEmpty ? p.muted : p.text)
                    if fromPack { Text("pack").font(p.label(9)).foregroundStyle(p.muted) }
                }
                if let name {
                    Text(status == .clash ? "\(used.count) clash" : status == .perApp && app.isEmpty ? "\(used.count) apps" : name)
                        .font(p.ui(9)).foregroundStyle(status == .clash ? p.error : p.accent).lineLimit(2)
                }
                Spacer(minLength: 0)
            }
            .padding(4)
            .frame(width: wide, height: 46, alignment: .topLeading)
            .background(used.isEmpty ? p.surface.opacity(0.5) : p.surface, in: RoundedRectangle(cornerRadius: p.smallCorner))
            .overlay(RoundedRectangle(cornerRadius: p.smallCorner).stroke(stroke, style: StrokeStyle(lineWidth: 1, dash: status == .overrides ? [3, 2] : [])))
        }
        .buttonStyle(.pbPlain)
        .disabled(used.isEmpty)
        .help(used.map { t in
            let where_: String
            switch t.scope {
            case .global: where_ = "everywhere"
            case .app(let b): where_ = "in \(AppNames.display(b))"
            case .window(let b, let w): where_ = "in \(AppNames.display(b)) windows \(w)"
            }
            return "\(model.library.displayName(t.commandID) ?? t.commandID), \(where_)" + (KeyboardMap.pack(of: t).map { " (from pack \($0))" } ?? "")
        }.joined(separator: "\n"))
    }
}

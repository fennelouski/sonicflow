import Combine
import SwiftUI
import AppKit
import ApplicationServices
import Engine
import Actions
import ScriptAPI

// MARK: Script editor

struct ScriptEditor: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p
    @Binding var source: String
    let locked: Bool
    /// The command's app, for the Insert menu.
    var app: String? = nil
    /// This command's run going on now, or its last one, for the console.
    var run: RunRecord? = nil
    /// The command's input keys, offered after `input.`.
    var inputKeys: [String] = []
    /// The command's name, for Copy for help.
    var commandName = "Script"
    /// The editor's step-through, which holds the breakpoints and the step a run is paused before.
    var stepper: StepThrough? = nil
    @State private var hint: ScriptCompletion?
    @State private var problem: String?
    @State private var checked = false
    @State private var countdown = 0
    /// Check's findings, with their lines, for the gutter.
    @State private var syntaxError: String?
    @State private var problems: [ScriptCheck.Problem] = []
    /// The run whose lines the gutter shows; cleared by an edit, since its line numbers may no longer match.
    @State private var markedRun: String?
    /// The gutter mark last clicked, shown under the editor.
    @State private var shownMark: Int?
    /// A line to put the cursor on, from the console or Go to line.
    @State private var reveal: CodeEditor.LineRequest?
    @State private var goingTo = false
    @State private var goToText = ""

    /// Gutter marks: Check's problems until the next edit, and the last run's lines until the script changes.
    private var marks: [Int: ScriptHighlight.Mark] {
        let shown = run.flatMap { $0.id == markedRun ? $0 : nil }
        return ScriptHighlight.marks(problems: checked ? problems : [], syntaxError: checked ? syntaxError : nil,
                                     steps: shown?.steps ?? [],
                                     runError: shown.flatMap { r in r.steps.contains { $0.status == .failed } ? nil : r.failure?.message })
    }

    var body: some View {
        VSplitView {
            VStack(alignment: .leading, spacing: 10) {
                CodeEditor(text: $source, font: p.nsMono(13), textColor: NSColor(p.text), editable: !locked,
                           complete: { ScriptTypes.completions.optionKeys($0) ?? ScriptTypes.completions.complete($0, inputs: inputKeys) },
                           onHint: { hint = $0 },
                           colors: CodeColors(p), api: ScriptTypes.completions.globalNames, marks: marks,
                           onMarkClick: { shownMark = $0 }, reveal: reveal,
                           breakpoints: stepper?.breakpoints ?? [],
                           onToggleBreakpoint: { line in
                               guard let stepper else { return }
                               stepper.breakpoints = ScriptBreakpoints.toggled(stepper.breakpoints, line)
                           },
                           currentLine: stepper?.pending?.line)
                    .padding(8)
                    .background(p.surface, in: RoundedRectangle(cornerRadius: p.cardCorner))
                    .overlay(RoundedRectangle(cornerRadius: p.cardCorner).strokeBorder(problem == nil ? p.border : p.error))
                    .onChange(of: source) { _, new in
                        checked = false; markedRun = nil; shownMark = nil; model.tour(.codeChanged)
                        if let stepper { stepper.breakpoints = ScriptBreakpoints.pruned(stepper.breakpoints, lineCount: new.components(separatedBy: "\n").count) }
                    }
                    .onChange(of: run?.id, initial: true) { _, id in markedRun = id }
                    .tourSpot(.code)
                    .popover(isPresented: $goingTo, arrowEdge: .top) {
                        HStack(spacing: 8) {
                            TextField("Line", text: $goToText).frame(width: 80)
                                .onSubmit { goTo() }
                                .accessibilityLabel("Line number")
                            Button("Go") { goTo() }.buttonStyle(.pbPrimary)
                        }.padding(12)
                    }
                    .background {
                        // Command-L: Go to line. Hidden, as the shortcut is the way in; the help line below names it.
                        Button("Go to line") { goToText = ""; goingTo = true }
                            .keyboardShortcut("l", modifiers: .command)
                            .opacity(0).accessibilityHidden(true)
                    }
                if let line = shownMark, let mark = marks[line] {
                    HStack(spacing: 10) {
                        Text("Line \(line): \(mark.help)").font(p.ui(13))
                            .foregroundStyle(mark.isTrouble ? p.error : p.text)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer()
                        if let run, run.id == markedRun, mark.fromRun, mark != .running {
                            LinkButton("Show the run") { model.pendingRunID = run.id; model.screen = .troubleshooting }
                        }
                        Button("Close") { shownMark = nil }.buttonStyle(.pb)
                    }
                    .accessibilityElement(children: .contain)
                }
                if let hint {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(hint.signature).font(p.mono(12)).foregroundStyle(p.text).lineLimit(1).truncationMode(.tail)
                        if let doc = hint.doc { Text(doc).font(p.ui(12)).foregroundStyle(p.muted).lineLimit(2) }
                    }
                }
                HStack {
                    Button("Check") {
                        // Syntax first; if it parses, the calls are checked against the script API.
                        syntaxError = JSRunner.check(source)
                        problems = syntaxError == nil
                            ? ScriptCheck.check(source, index: ScriptTypes.completions,
                                                actions: Set(ActionCatalog.all.map(\.name)), inputs: inputKeys)
                            : []
                        problem = syntaxError ?? (problems.isEmpty ? nil : problems.prefix(3).map(\.description).joined(separator: "\n"))
                        checked = true
                        // Said too, since a second check often finds the same.
                        if problem == nil { model.did("No errors") } else { model.did(syntaxError == nil ? "Checked: \(problems.count) to look at" : "Checked: the script has an error", .looking) }
                        model.tour(.checked)
                    }.buttonStyle(.pb).tourSpot(.check)
                    if !locked {
                        Menu {
                            ForEach(ScriptSnippets.all(app: app), id: \.title) { s in
                                Button(s.title) { source = ScriptSnippets.append(s.code, to: source); model.did("Added at the end of the script", .added) }
                            }
                            Divider()
                            Button("Click the control under the pointer (in 3 seconds)") { pick() }
                        } label: { MenuLabel("Insert") }
                        .pbMenu().tourSpot(.insertMenu)
                        if countdown > 0 { Tag("Hover over it… \(countdown)", .accent) }
                    }
                    if checked { problem == nil ? AnyView(Tag("No errors", .ok)) : AnyView(Text(problem!).font(p.ui(13)).foregroundStyle(p.error)) }
                    Spacer()
                    Button("Copy for help") { copyForHelp() }
                        .buttonStyle(.pb)
                        .help("Copies the script and its last run, with each step's line, as Markdown to paste where you ask for help.")
                    LinkButton("Script API reference") { model.openHelp("script-api") }.tourSpot(.reference)
                }
                Muted("Every call that touches an app is one step in the run log. Use await before each one. Inputs are in input, such as input.trackName. Type a dot or press Esc for suggestions. After a run, the line numbers show ✓ for lines that passed and ✕ where one failed; click a mark to read it. Click a line number for a breakpoint: a run pauses before that line's step. Command-F finds, Command-L goes to a line.", size: 12)
            }
            .padding(20)
            .frame(minHeight: 240)
            // Rows jump to their line while the script is as the run left it.
            ScriptConsole(run: run, onLine: run != nil && run?.id == markedRun ? { reveal = .init(line: $0) } : nil)
                .frame(minHeight: 120, idealHeight: 180)
                .tourSpot(.console)
        }
    }

    /// The script, and its last run while the script is unchanged since, on the clipboard as Markdown.
    func copyForHelp() {
        let v = ProcessInfo.processInfo.operatingSystemVersion
        let command = Command(id: run?.commandID ?? "script", name: commandName, app: app, kind: .script(source: source))
        let shown = run.flatMap { $0.id == markedRun ? $0 : nil }
        let text = RunReport.scriptHelp(command, run: shown, appVersion: app.flatMap { model.host.appVersion($0) },
                                        macOS: "\(v.majorVersion).\(v.minorVersion).\(v.patchVersion)")
        model.copy(text, saying: shown == nil ? "Copied the script" : "Copied the script and its last run")
    }

    func goTo() {
        if let n = Int(goToText.trimmingCharacters(in: .whitespaces)), n >= 1 { reveal = .init(line: n) }
        goingTo = false
    }

    /// Gives three seconds to move the pointer over a control, then adds a line that clicks it.
    func pick() {
        guard AXIsProcessTrusted() else { model.ask(for: .accessibility); return }
        countdown = 3
        Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { t in
            countdown -= 1
            if countdown <= 0 {
                t.invalidate()
                if let picked = UIInspector.element(at: NSEvent.mouseLocation) {
                    let target = InspectorSnippet.refine(UIInspector.target(for: picked), ancestors: UIInspector.ancestors(of: picked))
                    source = ScriptSnippets.append(InspectorSnippet.script(target, app: picked.pid.flatMap { NSRunningApplication(processIdentifier: $0)?.bundleIdentifier } ?? app), to: source)
                    model.did("Added a click on \(target.plainDescription)", .added)
                } else {
                    model.toast = "There was nothing to pick under the pointer. Try again over a button or field."
                }
            }
        }
    }
}

/// Under the script: each step the last run took, what log() wrote, and the error, with Stop while it runs.
struct ScriptConsole: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p
    var run: RunRecord?
    /// Called with a script line when a row that has one is clicked; nil makes rows plain.
    var onLine: ((Int) -> Void)? = nil

    /// A row's line, as a button that selects it in the editor, or nothing.
    @ViewBuilder func lineButton(_ line: Int?) -> some View {
        if let line, let onLine {
            Button("line \(line)") { onLine(line) }
                .buttonStyle(.pbPlain).font(p.mono(11)).foregroundStyle(p.accent)
                .accessibilityLabel("Go to line \(line)")
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                GroupLabel("Console")
                if let run { Text(run.status == .running ? "Running" : run.headline).font(p.ui(12)).foregroundStyle(p.muted) }
                Spacer()
                if let run, run.status == .running {
                    Button("Stop") { model.engine.cancel(runID: run.id) }.buttonStyle(.pbSmall)
                }
            }
            .padding(.horizontal, 20).padding(.vertical, 8)
            Rectangle().fill(p.border).frame(height: 1)
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 3) {
                        if let run {
                            ForEach(run.steps) { s in
                                HStack(alignment: .firstTextBaseline, spacing: 8) {
                                    Text(s.index).font(p.mono(11)).foregroundStyle(p.muted).frame(width: 34, alignment: .trailing)
                                    Text(s.summary).font(p.mono(12)).foregroundStyle(s.status == .failed ? p.error : p.text)
                                    lineButton(s.line)
                                    Spacer()
                                    Text(s.status == .running ? "…" : "\(s.durationMs) ms").font(p.mono(11)).foregroundStyle(p.muted)
                                }
                                if let m = s.message, s.status == .failed { Text(m).font(p.ui(12)).foregroundStyle(p.error).padding(.leading, 42) }
                            }
                            ForEach(Array(run.messages.enumerated()), id: \.offset) { i, m in
                                HStack(alignment: .firstTextBaseline, spacing: 8) {
                                    Text(m).font(p.mono(12)).foregroundStyle(p.muted)
                                    lineButton(run.messageLine(i))
                                }
                            }
                            if let f = run.failure, !run.steps.contains(where: { $0.status == .failed }) {
                                HStack(alignment: .firstTextBaseline, spacing: 8) {
                                    Text(f.message).font(p.ui(12)).foregroundStyle(p.error)
                                    lineButton(ScriptHighlight.syntaxErrorLine(f.message))
                                }
                            }
                            Color.clear.frame(height: 1).id("end")
                        } else {
                            Muted("Run the script to see each step here, with anything it logs.", size: 12)
                        }
                    }
                    .padding(.horizontal, 20).padding(.vertical, 10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .onChange(of: run?.steps.count) { proxy.scrollTo("end", anchor: .bottom) }
            }
        }
        .background(p.sidebar)
    }
}

// MARK: Inputs

struct InputsEditor: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p
    @Binding var inputs: [CommandInput]
    @Binding var presets: [CommandPreset]
    var commandID: String

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Muted("Inputs are asked for when the command runs. Use them in steps as {{key}}. Presets can fill them in.", size: 13)
                ForEach(Array(inputs.enumerated()), id: \.offset) { i, input in
                    Card {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                FieldLabel("Question")
                                PBTextField("Track name", text: Binding(get: { inputs[i].prompt }, set: { inputs[i].prompt = $0 })).named("Question")
                            }
                            VStack(alignment: .leading, spacing: 4) {
                                FieldLabel("Key")
                                PBTextField("trackName", text: Binding(get: { inputs[i].key }, set: { inputs[i].key = $0 }), mono: true).named("Key")
                            }.frame(width: 160)
                        }
                        HStack {
                            Picker("Type", selection: Binding(get: { inputs[i].type }, set: { inputs[i].type = $0 })) {
                                ForEach([CommandInput.InputType.text, .number, .choice, .bool, .file], id: \.self) { Text($0.rawValue.capitalized).tag($0) }
                            }.frame(width: 180)
                            PBTextField("Default", text: Binding(get: { inputs[i].defaultValue?.stringValue ?? "" },
                                                                 set: { inputs[i].defaultValue = $0.isEmpty ? nil : .string($0) }))
                            Button("Remove", role: .destructive) { inputs.remove(at: i); model.did("Removed the input", .removed) }.buttonStyle(.pbSmall)
                        }
                        if input.type == .choice {
                            PBTextField("Options, separated by commas", text: Binding(get: { inputs[i].options.joined(separator: ", ") },
                                                                                       set: { inputs[i].options = $0.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) } }))
                        }
                    }
                }
                Button { inputs.append(CommandInput(key: "value\(inputs.count + 1)", prompt: "Value")); model.did("Added an input", .added) } label: { Label("Add input", systemImage: "plus") }.buttonStyle(.pb)
                if !inputs.isEmpty { presetsSection }
            }
            .padding(20)
        }
    }
}

extension InputsEditor {
    /// Presets: named sets of input values. Each one can go on its own deck key or trigger.
    var presetsSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            Divider().padding(.vertical, 6)
            FieldLabel("Presets")
            Muted("A preset runs this command with saved answers, such as \"Backing vocal\" or \"Talkback\". Put each one on its own key or trigger. Leave a value empty to ask each time.", size: 13)
            PresetCards(inputs: inputs, presets: $presets, commandID: commandID)
        }
    }

    /// A short ID made from the name, kept when the preset is renamed so keys and triggers keep working.
    static func newPresetID(_ name: String, existing: [CommandPreset]) -> String {
        PresetCards.newPresetID(name, existing: existing)
    }
}

/// The inputs of a pack or team command you can't change: its own presets to read, and your own to add.
/// Yours are kept in your personal folder, so a pack update or team sync leaves them alone.
struct LockedInputsView: View {
    @Environment(\.palette) var p
    @Environment(AppModel.self) var model
    var command: Command
    @State private var mine: [CommandPreset] = []
    @State private var saved: [CommandPreset] = []

    var theirs: [CommandPreset] {
        let myKeys = Set(saved.map(\.key))
        return command.presets.filter { !myKeys.contains($0.key) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if command.inputs.isEmpty {
                    Muted("This command doesn't ask for anything, so it has no presets.", size: 13)
                } else {
                    Muted("Asks for: " + command.inputs.map(\.prompt).joined(separator: ", "), size: 13)
                    if !theirs.isEmpty {
                        FieldLabel("Presets in this command")
                        PresetCards(inputs: command.inputs, presets: .constant(theirs), commandID: command.id, readOnly: true)
                        Divider().padding(.vertical, 6)
                    }
                    HStack {
                        FieldLabel("My presets")
                        Spacer()
                        if mine != saved {
                            Button("Revert") { mine = saved; model.did("Back to the saved presets", .undone) }.buttonStyle(.pbSmall)
                            Button("Save my presets") { model.saveMyPresets(mine, for: command.id); saved = mine }.buttonStyle(.pbPrimary)
                        }
                    }
                    Muted("Add your own answers to this command, such as your usual track names. They stay on this Mac when the pack updates, and other people don't get them.", size: 13)
                    PresetCards(inputs: command.inputs, presets: $mine, commandID: command.id, taken: theirs)
                }
            }
            .padding(20)
        }
        .onAppear { saved = model.library.myPresets[command.id] ?? []; mine = saved }
    }
}

/// Cards for a list of presets, each with its values for the command's inputs.
struct PresetCards: View {
    @Environment(\.palette) var p
    @Environment(AppModel.self) var model
    var inputs: [CommandInput]
    @Binding var presets: [CommandPreset]
    var commandID: String
    var readOnly = false
    /// Presets the command already has, so new IDs don't clash with them.
    var taken: [CommandPreset] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(Array(presets.enumerated()), id: \.offset) { i, preset in
                Card {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            FieldLabel("Name")
                            PBTextField("Backing vocal", text: Binding(get: { presets[i].name }, set: { presets[i].name = $0 })).named("Name").disabled(readOnly)
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            FieldLabel("Reference")
                            HStack(spacing: 6) {
                                Text(CommandRef(commandID: commandID, presetKey: preset.key).string).font(p.mono(12)).foregroundStyle(p.muted).lineLimit(1).truncationMode(.middle)
                                Button("Copy") {
                                    model.copy(CommandRef(commandID: commandID, presetKey: preset.key).string, saying: "Copied the reference")
                                }.buttonStyle(.pbSmall)
                                pinButton(CommandRef(commandID: commandID, presetKey: preset.key).string)
                            }
                        }.frame(width: 220, alignment: .leading)
                    }
                    ForEach(inputs, id: \.key) { input in
                        HStack {
                            Text(input.prompt).font(p.ui(13)).foregroundStyle(p.text).frame(width: 160, alignment: .leading)
                            PBTextField(input.defaultValue?.stringValue.map { "Ask (default \($0))" } ?? "Ask each time",
                                        text: Binding(get: { presets[i].inputs[input.key]?.stringValue ?? presets[i].inputs[input.key].map { "\($0)" } ?? "" },
                                                      set: { presets[i].inputs[input.key] = $0.isEmpty ? nil : (input.type == .number ? Double($0).map(JSONValue.number) ?? .string($0) : .string($0)) })).named(input.prompt)
                                .disabled(readOnly)
                        }
                    }
                    if !readOnly {
                        HStack {
                            Spacer()
                            Button("Duplicate") { var copy = presets[i]; copy.name += " copy"; copy.presetID = Self.newPresetID(copy.name, existing: presets + taken); presets.insert(copy, at: i + 1); model.did("Made \(copy.name)", .added) }.buttonStyle(.pbSmall)
                            Button("Remove", role: .destructive) { presets.remove(at: i); model.did("Removed the preset", .removed) }.buttonStyle(.pbSmall)
                        }
                    }
                }
            }
            if !readOnly {
                Button {
                    let name = "Preset \(presets.count + taken.count + 1)"
                    presets.append(CommandPreset(id: Self.newPresetID(name, existing: presets + taken), name: name))
                    model.did("Added \(name)", .added)
                } label: { Label("Add preset", systemImage: "plus") }.buttonStyle(.pb)
            }
        }
    }

    /// Pins the preset to the top of search and the menu bar. Shown once the preset is saved, since a pin
    /// names the preset by its reference.
    @ViewBuilder func pinButton(_ ref: String) -> some View {
        let _ = model.libraryVersion
        if model.library.listing(ref) != nil {
            let pinned = model.library.isPinned(ref)
            Button { model.setPinned(ref, !pinned) } label: {
                Image(systemName: pinned ? "pin.fill" : "pin").foregroundStyle(pinned ? p.accent : p.muted)
            }
            .buttonStyle(.pbSmall)
            .help(pinned ? "Unpin: stop showing this preset first" : "Pin: show this preset first in search and the menu bar")
            .accessibilityLabel(pinned ? "Unpin preset" : "Pin preset")
        }
    }

    /// A short ID made from the name, kept when the preset is renamed so keys and triggers keep working.
    static func newPresetID(_ name: String, existing: [CommandPreset]) -> String {
        let base = name.lowercased().map { $0.isLetter || $0.isNumber ? String($0) : "-" }.joined()
            .split(separator: "-").joined(separator: "-")
        var id = base.isEmpty ? "preset" : base
        var n = 2
        while existing.contains(where: { $0.key == id }) { id = "\(base)-\(n)"; n += 1 }
        return id
    }
}

// MARK: Settings

struct CommandSettings: View {
    @Environment(\.palette) var p
    @Binding var command: Command

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    FieldLabel("App")
                    AppField(value: Binding(get: { command.app ?? "" }, set: { command.app = $0.isEmpty ? nil : $0 }), placeholder: "Any app")
                    Muted("Commands for one app queue behind each other, so two never fight over the same window.", size: 12)
                }
                VStack(alignment: .leading, spacing: 4) {
                    FieldLabel("Description")
                    PBTextField("What it does", text: Binding(get: { command.summary ?? "" }, set: { command.summary = $0.isEmpty ? nil : $0 })).named("Description")
                }
                VStack(alignment: .leading, spacing: 4) {
                    FieldLabel("Tags")
                    PBTextField("tracking, vocals", text: Binding(get: { command.tags.joined(separator: ", ") },
                                                                set: { command.tags = $0.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty } })).named("Tags")
                }
                VStack(alignment: .leading, spacing: 4) {
                    FieldLabel("Needs app version")
                    PBTextField(">=2024.3", text: Binding(get: { command.requires?.appVersion ?? "" },
                                                         set: { command.requires = $0.isEmpty ? nil : Requirements(appVersion: $0) }), mono: true).named("Needs app version")
                }
                VStack(alignment: .leading, spacing: 6) {
                    FieldLabel("If a step fails")
                    Picker("If a step fails", selection: Binding(get: { onErrorTag }, set: { setOnError($0) })) {
                        Text("Stop").tag("stop")
                        Text("Keep going").tag("continue")
                        Text("Run a cleanup command").tag("cleanup")
                    }.labelsHidden().pickerStyle(.radioGroup)
                    if case .cleanup(let id) = command.onError {
                        PBTextField("Cleanup command ID", text: Binding(get: { id }, set: { command.onError = .cleanup(commandID: $0) }), mono: true)
                    }
                }
                CheckRow("Changes the session. Save first, so it can be undone.", isOn: $command.destructive)
                CheckRow("Favorite", isOn: $command.favorite)
                Muted("ID \(command.id) · version \(command.version)", size: 12)
            }
            .padding(20)
        }
    }

    var onErrorTag: String {
        switch command.onError { case .stop: return "stop"; case .continue: return "continue"; case .cleanup: return "cleanup" }
    }
    func setOnError(_ t: String) {
        switch t {
        case "continue": command.onError = .continue
        case "cleanup": command.onError = .cleanup(commandID: "")
        default: command.onError = .stop
        }
    }
}

// MARK: History

struct CommandHistory: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p
    let command: Command
    /// The saved version shown against the current one.
    @State private var previewing: URL?

    /// The saved version's lines against the command as it is now.
    func diff(_ url: URL) -> [VersionDiff.Line]? {
        guard let old = try? CommandFile.load(url) else { return nil }
        return VersionDiff.diff(old: VersionDiff.lines(old), new: VersionDiff.lines(command))
    }

    @ViewBuilder func preview(_ url: URL) -> some View {
        if let lines = diff(url) {
            VStack(alignment: .leading, spacing: 6) {
                Text(VersionDiff.summary(lines)).font(p.ui(12)).foregroundStyle(p.muted)
                Muted("− lines are in this version and not now; + lines are new since. Restore brings this version back.", size: 12)
                ScrollView {
                    VStack(alignment: .leading, spacing: 1) {
                        ForEach(Array(lines.prefix(400).enumerated()), id: \.offset) { _, l in
                            Text((l.kind == .added ? "+ " : l.kind == .removed ? "− " : "  ") + l.text)
                                .font(p.mono(12))
                                .foregroundStyle(l.kind == .added ? p.ok : l.kind == .removed ? p.error : p.muted)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .accessibilityLabel((l.kind == .added ? "Added: " : l.kind == .removed ? "Removed: " : "") + l.text)
                        }
                    }.padding(8)
                }
                .frame(maxHeight: 260)
                .background(p.background, in: RoundedRectangle(cornerRadius: p.smallCorner))
            }
            .padding(.vertical, 6)
        } else {
            Muted("This version couldn't be read.", size: 12).padding(.vertical, 6)
        }
    }

    var body: some View {
        let versions = model.library.history(forCommand: command.id)
        let runs = model.runs.filter { $0.commandID == command.id }.prefix(20)
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Card(padding: 6) {
                    VStack(alignment: .leading, spacing: 0) {
                        Row(divider: false) { SectionTitle("Saved versions", art: .history); Spacer(); Muted("Last \(Library.historyLimit) are kept", size: 12) }
                        ForEach(versions, id: \.self) { url in
                            Row {
                                Text(url.deletingPathExtension().lastPathComponent).font(p.mono(13)).foregroundStyle(p.text)
                                Spacer()
                                Button(previewing == url ? "Hide" : "Preview") { previewing = previewing == url ? nil : url }
                                    .buttonStyle(.pbSmall)
                                Button("Restore") {
                                    do { try model.library.restore(commandID: command.id, from: url); model.reload(); model.did("Restored that version", .undone) }
                                    catch { model.toast = "Couldn't restore: \(error.localizedDescription)" }
                                }.buttonStyle(.pbSmall)
                            }
                            if previewing == url { preview(url) }
                        }
                        if versions.isEmpty { Row { Muted("No earlier versions yet.", size: 13) } }
                    }.padding(.horizontal, 10)
                }
                Card(padding: 6) {
                    VStack(alignment: .leading, spacing: 0) {
                        Row(divider: false) { SectionTitle("Recent runs", art: .clock) }
                        ForEach(Array(runs), id: \.id) { r in
                            Row {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(r.headline).font(p.ui(14, .semibold)).foregroundStyle(p.text)
                                    Text("\(r.startedAt.formatted(date: .abbreviated, time: .standard)) · \(r.trigger ?? "")").font(p.ui(12)).foregroundStyle(p.muted)
                                }
                                Spacer()
                                Tag(r.status)
                            }
                        }
                        if runs.isEmpty { Row { Muted("Not run yet.", size: 13) } }
                    }.padding(.horizontal, 10)
                }
                let used = model.library.usedBy(command.id)
                if !used.isEmpty {
                    Card {
                        SectionTitle("Used by", art: .puzzle)
                        ForEach(Array(used.enumerated()), id: \.offset) { _, ref in Text(String(describing: ref)).font(p.ui(13)).foregroundStyle(p.muted) }
                    }
                }
            }
            .padding(20)
        }
    }
}

// MARK: Run log panel (Studio's third column)

struct RunLogPanel: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                GroupLabel("Run log").padding(.bottom, 8)
                ForEach(model.running + model.runs.prefix(40), id: \.id) { r in
                    Row(divider: true) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(r.commandName).font(p.ui(14, .semibold)).foregroundStyle(p.text).lineLimit(1)
                            Text(r.headline).font(p.ui(12)).foregroundStyle(p.muted)
                        }
                        Spacer()
                        Tag(r.status)
                    }
                    .contentShape(Rectangle())
                    .onPress { model.selectedCommandID = r.commandID }
                }
            }
            .padding(16)
        }
        .background(p.sidebar)
    }
}

// MARK: UI inspector

/// Reads the control under the pointer, for building targets.
enum UIInspector {
    /// `point` in AppKit screen coordinates (origin bottom-left).
    static func element(at point: NSPoint) -> AXNode? {
        guard let screen = NSScreen.screens.first else { return nil }
        let y = screen.frame.maxY - point.y
        var el: AXUIElement?
        guard AXUIElementCopyElementAtPosition(AXUIElementCreateSystemWide(), Float(point.x), Float(y), &el) == .success, let el else { return nil }
        return AXNode(el)
    }

    static func shortRole(_ role: String?) -> String? {
        guard let role else { return nil }
        return role.hasPrefix("AX") ? String(role.dropFirst(2)).prefix(1).lowercased() + String(role.dropFirst(3)) : role
    }

    /// The controls between the window and this one, outermost first, not counting the window.
    static func ancestors(of node: AXNode) -> [InspectorSnippet.Ancestor] {
        var out: [InspectorSnippet.Ancestor] = []
        var cur = node.parent
        while let n = cur, out.count < 30 {
            let role = n.role
            if role == "AXWindow" || role == "AXApplication" { break }
            out.append(.init(role: shortRole(role), label: n.bestLabel))
            cur = n.parent
        }
        return out.reversed()
    }

    /// The most stable description: role and label, with the window and an index path as fallbacks.
    static func target(for node: AXNode) -> Target {
        var t = Target()
        t.role = shortRole(node.role)
        t.label = node.bestLabel
        t.identifier = node.identifier
        if let found = AXFinder.path(of: node) {
            t.window = found.window
            if t.label == nil && t.identifier == nil { t.path = found.path }
        }
        return t
    }
}

/// A live view of what's under the pointer. Opened from the Run menu, Library and Troubleshooting.
struct InspectorWindow: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p
    @State private var info: [(String, String)] = []
    @State private var target = Target()
    @State private var ancestors: [InspectorSnippet.Ancestor] = []
    @State private var appID: String?
    @State private var paused: String?
    @State private var copied: String?
    let timer = Timer.publish(every: 0.25, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                GroupLabel("UI inspector")
                Spacer()
                if let paused { Tag(paused, .accent) }
            }
            Muted("Point at any control to see how commands will find it. Hold Option to keep it while you move to the buttons.", size: 13)
            if !AXIsProcessTrusted() {
                Button("Allow Accessibility") { model.ask(for: .accessibility) }.buttonStyle(.pbPrimary)
            }
            ForEach(Array(info.enumerated()), id: \.offset) { _, pair in
                let (k, v) = pair
                HStack(alignment: .top) {
                    Text(k).font(p.mono(12)).foregroundStyle(p.muted).frame(width: 90, alignment: .leading)
                    Text(v).font(p.mono(12)).foregroundStyle(p.text).textSelection(.enabled)
                }
            }
            if !ancestors.isEmpty {
                FieldLabel("Inside")
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(Array(ancestors.enumerated()), id: \.offset) { i, a in
                        Text(String(repeating: "  ", count: i) + (a.role ?? "?") + (a.label.map { " \u{201C}\($0)\u{201D}" } ?? ""))
                            .font(p.mono(11)).foregroundStyle(p.muted).lineLimit(1)
                    }
                }
            }
            Text(target.plainDescription).font(p.ui(14, .semibold)).foregroundStyle(p.text)
            HStack {
                Button("Copy as step") {
                    copy((try? JSONValue.encodeString(.object(InspectorSnippet.step(target).json), pretty: true)) ?? "", "Step copied. Paste it into a command's steps.")
                }.buttonStyle(.pb)
                Button("Copy as script") { copy(InspectorSnippet.script(target, app: appID), "Script line copied.") }.buttonStyle(.pb)
            }
            if let copied { Muted(copied, size: 12) }
        }
        .padding(16)
        .frame(width: 400)
        .background(p.background)
        .onReceive(timer) { _ in refresh() }
    }

    func copy(_ text: String, _ note: String) {
        model.copy(text)
        copied = note
    }

    func refresh() {
        if NSEvent.modifierFlags.contains(.option) { paused = "Held"; return }
        guard AXIsProcessTrusted(), let node = UIInspector.element(at: NSEvent.mouseLocation) else { return }
        // Pointing at this window, or any of SonicFlow's, keeps what was there before.
        if node.pid == ProcessInfo.processInfo.processIdentifier { paused = "Paused"; return }
        paused = nil
        let chain = UIInspector.ancestors(of: node)
        ancestors = chain
        appID = node.pid.flatMap { NSRunningApplication(processIdentifier: $0)?.bundleIdentifier }
        let t = InspectorSnippet.refine(UIInspector.target(for: node), ancestors: chain)
        if t != target { copied = nil }
        target = t
        info = [("Role", node.role ?? "-"), ("Label", node.bestLabel ?? "-"), ("Identifier", node.identifier ?? "-"),
                ("Window", t.window ?? "-"), ("Inside", t.within ?? "-"),
                ("Value", node.value.stringValue ?? node.value.doubleValue.map { String($0) } ?? "-"),
                ("Path", AXFinder.path(of: node).map { $0.path.map(String.init).joined(separator: ".") } ?? "-"),
                ("Actions", node.actions.joined(separator: ", "))]
    }
}

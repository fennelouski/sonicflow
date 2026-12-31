import SwiftUI
import AppKit
import Engine
import Actions

/// The step list. Drag to reorder, click to edit, and see each step's result from the last run.
struct StepList: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p
    @Environment(\.accessibilityReduceMotion) var calm
    @Binding var steps: [Step]
    @Binding var selection: UUID?
    let run: RunRecord?
    let locked: Bool
    /// The command's app, for Copy as script.
    var app: String? = nil
    /// Run from here: called with the step's run number (turned-off steps aren't counted).
    var runFrom: ((Int) -> Void)? = nil
    @State private var picking = false

    /// The last run's result for a step, by its run number.
    private func record(_ number: Int) -> StepRecord? { run?.steps.first { $0.index == "\(number)" } }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            List(selection: $selection) {
                ForEach(Array(steps.enumerated()), id: \.element.id) { i, step in
                    // The run numbers steps that are on, so a turned-off step earlier doesn't shift the results.
                    let number = steps[..<i].filter { !$0.disabled }.count + 1
                    StepRow(index: i + 1, step: step, record: step.disabled ? nil : record(number),
                            first: i == 0, last: i == steps.count - 1, selected: selection == step.id,
                            above: i > 0 && record(number - 1)?.status == .passed)
                        .tag(step.id)
                        .listRowInsets(EdgeInsets())
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                        .contextMenu {
                            if let runFrom {
                                Button("Run from here") { runFrom(number) }.disabled(step.disabled)
                                Divider()
                            }
                            Button(step.disabled ? "Turn on" : "Turn off") { steps[i].disabled.toggle(); model.did("Step \(i + 1) is \(steps[i].disabled ? "off" : "on")", steps[i].disabled ? .off : .done) }
                            Button("Duplicate") { var copy = Step(json: .object(step.json)); copy.note = step.note; steps.insert(copy, at: i + 1); model.did("Duplicated step \(i + 1)", .added) }
                            Button("Delete", role: .destructive) { steps.remove(at: i); model.did("Deleted step \(i + 1)", .removed) }
                            Divider()
                            Button("Copy as script") {
                                model.copy(MacroToScript.lines([step], app: app), saying: "Copied step \(i + 1) as script")
                            }
                        }
                }
                .onMove { from, to in if !locked { steps.move(fromOffsets: from, toOffset: to); model.did("Moved") } }
                .onDelete { idx in if !locked { steps.remove(atOffsets: idx); model.did("Deleted the step", .removed) } }
            }
            .listStyle(.plain)
            .accessibilityLabel("Steps")
            .scrollContentBackground(.hidden)
            .fadedFoot()
            // Steps make room for a new one and close up after a deleted one.
            .animation(.move.unless(calm), value: steps.map(\.id))
            .onDeleteCommand { if !locked, let s = selection { steps.removeAll { $0.id == s }; model.did("Deleted the step", .removed) } }
            HStack {
                Button { picking = true } label: { Label("Add step", systemImage: "plus") }
                    .buttonStyle(.pb).disabled(locked)
                    .tourSpot(.addStep)
                    .popover(isPresented: $picking, arrowEdge: .bottom) {
                        ActionPicker { name in
                            let s = ActionPicker.newStep(name)
                            if let sel = selection, let i = steps.firstIndex(where: { $0.id == sel }) { steps.insert(s, at: i + 1) } else { steps.append(s) }
                            selection = s.id
                            picking = false
                            model.did("Added a step", .added)
                        }
                        .environment(\.palette, p)
                    }
                Spacer()
                if let run { RunSummary(run: run) }
            }
            .padding(.horizontal, 20).padding(.vertical, 12)
        }
    }
}

struct RunSummary: View {
    @Environment(\.palette) var p
    let run: RunRecord
    var body: some View {
        HStack(spacing: 8) {
            if run.status == .running || run.status == .queued { ProgressView().controlSize(.small) }
            Text(run.headline).font(p.ui(13)).foregroundStyle(p.muted)
            Tag(run.status)
        }
    }
}

func statusText(_ s: RunRecord.Status, dry: Bool = false) -> String {
    if dry && s == .passed { return "Dry run" }
    switch s {
    case .passed: return "Passed"
    case .passedWithErrors: return "Passed with errors"
    case .failed: return "Failed"
    case .running: return "Running"
    case .queued: return "Waiting"
    case .stopped: return "Ended early"
    case .cancelled: return "Cancelled"
    }
}

func statusText(_ s: StepRecord.Status) -> String {
    switch s {
    case .pending: return "waiting"
    case .running: return "running"
    case .passed: return "ok"
    case .failed: return "failed"
    case .skipped: return "skipped"
    case .dry: return "preview"
    }
}

func statusSymbol(_ s: RunRecord.Status, dry: Bool = false) -> String {
    if dry && s == .passed { return "eye.fill" }
    switch s {
    case .passed: return "checkmark"
    case .passedWithErrors: return "exclamationmark"
    case .failed: return "xmark"
    case .running: return "play.fill"
    case .queued: return "clock.fill"
    case .stopped, .cancelled: return "stop.fill"
    }
}

func statusKind(_ s: RunRecord.Status) -> TagKind {
    switch s {
    case .passed: return .ok
    case .failed: return .error
    case .passedWithErrors, .running, .queued: return .accent
    default: return .plain
    }
}

/// One step on the command's signal line. The line runs down through every step and lights as far as the last run
/// got: a passed step turns its stretch green, the one running now glows, and a failed one stops it in red.
struct StepRow: View {
    @Environment(\.palette) var p
    @Environment(\.accessibilityReduceMotion) var calm
    let index: Int
    let step: Step
    let record: StepRecord?
    var first = false
    var last = false
    var selected = false
    /// The step before this one passed, so the line is lit down to here.
    var above = false

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            node
            HStack(alignment: .center, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(StepGlyph.title(step)).font(p.ui(14, .medium)).foregroundStyle(step.disabled ? p.muted : p.text)
                        .strikethrough(step.disabled).lineLimit(2)
                    HStack(spacing: 6) {
                        Text(ActionCatalog.spec(step.action)?.title ?? step.action).font(p.ui(12)).foregroundStyle(p.muted)
                        if step.optional { Tag("Optional") }
                        if step.retries > 0 { Tag("Retry \(step.retries)×") }
                        if let s = step.saveAs { Tag("→ \(s)") }
                    }
                    if let m = record?.message, record?.status == .failed {
                        Text(m).font(p.ui(12)).foregroundStyle(p.error).fixedSize(horizontal: false, vertical: true)
                    } else if let m = record?.message, record?.status == .dry || record?.status == .skipped {
                        Text(m).font(p.ui(12)).foregroundStyle(p.muted).fixedSize(horizontal: false, vertical: true)
                    } else if let t = record?.matchedTarget {
                        Text("Matched \(t)").font(p.ui(12)).foregroundStyle(p.muted).lineLimit(1)
                    }
                    if let note = step.note, !note.isEmpty { Text(note).font(p.ui(12)).italic().foregroundStyle(p.muted) }
                    let nested = Step.nestedKeys.reduce(0) { $0 + step.nested($1).count }
                    if nested > 0 { Text("\(nested) steps inside").font(p.ui(12)).foregroundStyle(p.muted) }
                }
                Spacer(minLength: 0)
                if record?.status == .running { Text("Running").font(p.ui(12)).foregroundStyle(p.accent) }
                else if let r = record, r.durationMs > 0 { Text("\(r.durationMs) ms").font(p.mono(11)).foregroundStyle(p.muted) }
            }
            .padding(.horizontal, 14).padding(.vertical, 9 * p.spacing)
            .frame(minHeight: 50 * p.spacing)
            .background(RaisedFill(top: selected ? p.selectedTop : p.surfaceTop, fill: selected ? p.selected : p.surface, radius: p.cardCorner))
            .overlay(RoundedRectangle(cornerRadius: p.cardCorner).strokeBorder(selected ? p.accent : p.hairline, lineWidth: selected ? 1.5 : 1))
            .padding(.vertical, 4)
        }
        .padding(.leading, 20).padding(.trailing, 24)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Step \(index). \(StepGlyph.title(step))\(record.map { ", \(statusText($0.status))" } ?? "")")
        .accessibilityValue(record?.message ?? "")
    }

    var node: some View {
        ZStack {
            VStack(spacing: 0) {
                wire(lit: above, shown: !first, away: .top)
                wire(lit: record?.status == .passed, shown: !last, away: .bottom)
            }
            // The list can leave a hairline between rows; run the line over it.
            .padding(.vertical, -2)
            IconTile(symbol: StepGlyph.symbol(step.action), size: 30, color: record?.status == .running ? color : nil, live: record?.status == .running)
                .opacity(step.disabled ? 0.5 : 1)
                // How it went, on the corner of the step's own icon.
                .overlay(alignment: .bottomTrailing) {
                    if let badge, let color {
                        Image(systemName: badge).font(.system(size: 8, weight: .heavy)).foregroundStyle(p.isDark ? p.background : .white)
                            .frame(width: 16, height: 16).background(color, in: Circle())
                            .overlay(Circle().strokeBorder(p.background, lineWidth: 1.5).padding(-1.5))
                            .offset(x: 5, y: 5)
                            .transition(calm ? .opacity : .scale(scale: 0.3).combined(with: .opacity))
                    }
                }
                .scaleEffect(record?.status == .running && !calm ? 1.12 : 1)
        }
        .frame(width: 30)
        .frame(maxHeight: .infinity)
        .animation(calm ? .fade : .move, value: record?.status)
        .animation(.fade, value: above)
    }

    var badge: String? {
        switch record?.status {
        case .passed?: return "checkmark"
        case .failed?: return "xmark"
        case .dry?: return "eye.fill"
        default: return nil
        }
    }

    /// Half of the line between two steps. Unlit, it leaves the step in that step's color and fades toward the next.
    func wire(lit: Bool, shown: Bool, away: UnitPoint) -> some View {
        let own = p.flat ? p.border : Color(hex: SymbolHue.of(StepGlyph.symbol(step.action)).top).opacity(0.75)
        return Rectangle().fill(LinearGradient(colors: !shown ? [.clear] : lit ? [p.ok] : [p.border, own], startPoint: away, endPoint: away == .top ? .bottom : .top))
            .frame(width: 2).frame(maxHeight: .infinity)
    }

    var color: Color? {
        switch record?.status {
        case .passed?: return p.ok
        case .failed?: return p.error
        case .running?, .dry?: return p.accent
        default: return nil
        }
    }
}

// MARK: Action picker

struct ActionPicker: View {
    @Environment(\.palette) var p
    let choose: (String) -> Void
    @State private var query = ""
    /// The action whose help shows on the right: the one under the pointer, or picked with the arrow keys.
    @State private var highlighted: String?

    static func newStep(_ name: String) -> Step {
        var s = Step(action: name)
        switch name {
        case "flow.if": s["condition"] = ["var": "result", "equals": true]; s["then"] = []; s["else"] = []
        case "flow.repeat": s["times"] = 2; s["steps"] = []
        case "flow.forEach": s["items"] = ["a", "b"]; s["as"] = "item"; s["steps"] = []
        case "flow.try": s["steps"] = []; s["catch"] = []
        case "wait.time": s["ms"] = 500
        default: break
        }
        return s
    }

    var groups: [(String, [ActionSpec])] {
        let specs = ActionCatalog.all.filter { s in
            query.isEmpty || FuzzyMatch.score(query, "\(s.group) \(s.title) \(s.summary) \(s.name)") != nil
        }
        return ActionCatalog.groups.compactMap { g in
            let items = specs.filter { $0.group == g }
            return items.isEmpty ? nil : (g, items)
        }
    }

    /// Every action shown, in order, for the arrow keys.
    var shown: [ActionSpec] { groups.flatMap(\.1).filter { $0.release == "V1" } }

    func move(_ by: Int) -> KeyPress.Result {
        let list = shown
        guard !list.isEmpty else { return .ignored }
        let i = list.firstIndex { $0.name == highlighted }.map { $0 + by } ?? (by > 0 ? 0 : list.count - 1)
        highlighted = list[min(list.count - 1, max(0, i))].name
        return .handled
    }

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            list
            Divider()
            ActionHelp(spec: (highlighted.flatMap(ActionCatalog.spec) ?? shown.first))
                .frame(width: 260)
        }
        .frame(width: 640, height: 460)
        .background(p.background)
        .onKeyPress(.downArrow) { move(1) }
        .onKeyPress(.upArrow) { move(-1) }
        .onKeyPress(.return) {
            guard let name = highlighted ?? shown.first?.name else { return .ignored }
            choose(name); return .handled
        }
    }

    var list: some View {
        VStack(alignment: .leading, spacing: 10) {
            PBTextField("Search actions", text: $query, icon: "magnifyingglass")
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(Array(groups.enumerated()), id: \.offset) { _, entry in
                        let (group, specs) = entry
                        VStack(alignment: .leading, spacing: 4) {
                            GroupLabel(group)
                            ForEach(specs, id: \.name) { spec in
                                Button { choose(spec.name) } label: {
                                    HStack(spacing: 10) {
                                        IconTile(symbol: StepGlyph.symbol(spec.name))
                                        VStack(alignment: .leading, spacing: 1) {
                                            Text(spec.title).font(p.ui(13, .medium)).foregroundStyle(p.text)
                                            Text(spec.summary).font(p.ui(12)).foregroundStyle(p.muted)
                                        }
                                        Spacer()
                                        if spec.release != "V1" { Tag(spec.release) }
                                    }
                                    .padding(.vertical, 4).padding(.horizontal, 4).contentShape(Rectangle())
                                    .background(highlighted == spec.name ? p.selected : .clear, in: RoundedRectangle(cornerRadius: p.radius))
                                }
                                .buttonStyle(.pbPlain)
                                .disabled(spec.release != "V1")
                                .onHover { if $0 { highlighted = spec.name } }
                            }
                        }
                    }
                }
            }
        }
        .padding(14)
        .frame(width: 380)
    }
}

/// What an action does, its settings, what a dry run does with it and an example, beside the action picker.
struct ActionHelp: View {
    @Environment(\.palette) var p
    let spec: ActionSpec?

    var body: some View {
        ScrollView {
            if let spec {
                VStack(alignment: .leading, spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(spec.title).font(p.ui(15, .semibold)).foregroundStyle(p.text)
                        Text(spec.name).font(p.mono(11)).foregroundStyle(p.muted).textSelection(.enabled)
                    }
                    Text(spec.summary.hasSuffix(".") ? spec.summary : spec.summary + ".").font(p.ui(13)).foregroundStyle(p.text)
                    if !spec.params.isEmpty {
                        GroupLabel("Settings")
                        ForEach(spec.params, id: \.key) { param in
                            VStack(alignment: .leading, spacing: 0) {
                                Text(param.label + (param.required ? ", required" : "")).font(p.ui(12, .semibold)).foregroundStyle(p.text)
                                Text(ActionReference.kindName(param.kind) + (param.placeholder.map { ", such as \($0)" } ?? ""))
                                    .font(p.ui(11)).foregroundStyle(p.muted)
                            }
                        }
                    }
                    GroupLabel("Dry run")
                    Muted(ActionExamples.dryRun(spec), size: 12)
                    if let ex = ActionExamples.byName[spec.name] {
                        GroupLabel("Example")
                        Muted(ex, size: 12)
                    }
                    Muted("Gives up after \(spec.defaultTimeoutMs / 1000 > 0 ? "\(spec.defaultTimeoutMs / 1000) s" : "\(spec.defaultTimeoutMs) ms") unless the step says otherwise.\(spec.macOnly ? " Mac app only." : "")", size: 11)
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}

// MARK: Inspector

/// Finds the selected step anywhere in the tree, including inside if/repeat blocks, and edits it in place.
struct StepInspectorHost: View {
    @Environment(\.palette) var p
    @Binding var steps: [Step]
    let selection: UUID?
    let commandApp: String?
    let locked: Bool

    var body: some View {
        ScrollView {
            if let id = selection, let binding = Self.binding(for: id, in: $steps) {
                StepInspector(step: binding, commandApp: commandApp).disabled(locked).padding(20)
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    SectionTitle("Step settings")
                    Muted("Pick a step to change it. Drag steps to reorder them.", size: 13)
                }.padding(20).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .background(p.sidebar)
    }

    static func binding(for id: UUID, in steps: Binding<[Step]>) -> Binding<Step>? {
        guard let i = steps.wrappedValue.firstIndex(where: { $0.id == id }) else { return nil }
        return steps[i]
    }
}

struct StepInspector: View {
    @Environment(\.palette) var p
    @Binding var step: Step
    let commandApp: String?

    var spec: ActionSpec? { ActionCatalog.spec(step.action) }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                GroupLabel(spec?.group ?? "Step")
                Text(spec?.title ?? step.action).font(p.ui(15, .semibold)).foregroundStyle(p.text)
                if let s = spec?.summary { Muted(s, size: 13) }
                if spec?.macOnly == true, !AXIsProcessTrusted(), ["UI", "Menu", "Window", "Wait"].contains(spec?.group ?? "") {
                    Text("Needs Accessibility permission.").font(p.ui(12)).foregroundStyle(p.error)
                }
            }
            ForEach(spec?.params ?? [], id: \.key) { param in
                ParamField(step: $step, param: param, commandApp: commandApp)
            }
            Rectangle().fill(p.border).frame(height: 1)
            VStack(alignment: .leading, spacing: 10) {
                GroupLabel("Behavior")
                HStack {
                    LabeledNumber(label: "Timeout (ms)", value: Binding(get: { step.timeoutMs }, set: { step.timeoutMs = $0 }),
                                  placeholder: "\(spec?.defaultTimeoutMs ?? Engine.defaultTimeoutMs)")
                    LabeledNumber(label: "Retries", value: Binding(get: { step.retries == 0 ? nil : step.retries }, set: { step.retries = $0 ?? 0 }), placeholder: "0")
                }
                CheckRow("Keep going if this step fails", isOn: Binding(get: { step.optional }, set: { step.optional = $0 }))
                if !step.optional {
                    FieldLabel("If this fails, say")
                    PBTextField("Such as: Select a track first", text: Binding(get: { step.json["failMessage"]?.stringValue ?? "" }, set: { step.failMessage = $0 })).named("If this fails, say")
                }
                CheckRow("Turned off", isOn: Binding(get: { step.disabled }, set: { step.disabled = $0 }))
                FieldLabel("Only on app versions")
                PBTextField("Every version, or such as <13 or >=12.3", text: Binding(get: { step.appVersions ?? "" }, set: { step.appVersions = $0 }), mono: true).named("Only on app versions")
                if let v = step.appVersions, !VersionRequirement.isValid(v) {
                    Text("Write a range such as <13, >=12.3 or >=12, <12.3.").font(p.ui(12)).foregroundStyle(p.error)
                }
                if !(spec?.params.contains { $0.key == "saveAs" } ?? false) {
                    FieldLabel("Save result as")
                    PBTextField("variable name", text: Binding(get: { step.saveAs ?? "" }, set: { step.saveAs = $0.isEmpty ? nil : $0 }), mono: true).named("Save result as")
                }
                FieldLabel("Note")
                PBTextField("Why this step is here", text: Binding(get: { step.note ?? "" }, set: { step.note = $0.isEmpty ? nil : $0 })).named("Note")
            }
        }
    }
}

struct FieldLabel: View {
    @Environment(\.palette) var p
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View { Text(text).font(p.label(12)).foregroundStyle(p.muted) }
}

struct LabeledNumber: View {
    @Environment(\.palette) var p
    let label: String
    @Binding var value: Int?
    let placeholder: String
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            FieldLabel(label)
            PBTextField(placeholder, text: Binding(get: { value.map(String.init) ?? "" }, set: { value = Int($0.filter(\.isNumber)) }), mono: true).named(label)
        }
    }
}

/// One parameter field, chosen by the parameter's kind.
struct ParamField: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p
    @Binding var step: Step
    let param: ActionSpec.Param
    let commandApp: String?
    @State private var inspecting = false

    func text(_ key: String) -> Binding<String> {
        Binding(get: { step[key]?.stringValue ?? step[key].map { v -> String in
            if let d = v.doubleValue { return d == d.rounded() ? String(Int(d)) : String(d) }
            return (try? JSONValue.encodeString(v, pretty: false)) ?? ""
        } ?? "" },
                set: { step[key] = $0.isEmpty ? nil : .string($0) })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                FieldLabel(param.label)
                if param.required { Text("required").font(p.ui(11)).foregroundStyle(p.muted) }
            }
            field
        }
    }

    @ViewBuilder var field: some View {
        switch param.kind {
        case .text, .file:
            HStack {
                PBTextField(param.placeholder ?? "", text: text(param.key)).named(param.label)
                if param.kind == .file { Button("Choose…") { chooseFile() }.buttonStyle(.pbSmall) }
            }
        case .multiline:
            TextEditor(text: text(param.key))
                .font(p.mono(13)).frame(minHeight: 90)
                .scrollContentBackground(.hidden)
                .padding(8).background(p.background, in: RoundedRectangle(cornerRadius: p.radius))
                .overlay(RoundedRectangle(cornerRadius: p.radius).strokeBorder(p.border))
                .accessibilityLabel(param.label)
        case .number:
            PBTextField(param.placeholder ?? "", text: Binding(get: { text(param.key).wrappedValue },
                                                               set: { step[param.key] = Double($0).map(JSONValue.number) ?? ($0.isEmpty ? nil : .string($0)) }), mono: true).named(param.label)
        case .bool:
            CheckRow(param.label, isOn: Binding(get: { step[param.key]?.boolValue ?? false }, set: { step[param.key] = .bool($0) }))
        case .choice(let options):
            PBPicker(param.label, current: (step[param.key]?.stringValue ?? options.first ?? "").capitalized,
                     selection: Binding(get: { step[param.key]?.stringValue ?? options.first ?? "" }, set: { step[param.key] = .string($0) })) {
                ForEach(options, id: \.self) { Text($0.capitalized).tag($0) }
            }
        case .keys:
            KeyRecorder(value: text(param.key))
        case .app:
            AppField(value: Binding(get: { step[param.key]?.stringValue ?? "" }, set: { step[param.key] = $0.isEmpty ? nil : .string($0) }),
                     placeholder: commandApp.map { "Command's app: \(AppNames.display($0))" } ?? "Frontmost app")
        case .menuPath:
            // Most menu paths are "path"; a Right-click step's item is "item".
            MenuPathField(path: Binding(get: { step[param.key]?.arrayValue?.compactMap(\.stringValue) ?? [] },
                                        set: { step[param.key] = $0.isEmpty ? nil : .array($0.map(JSONValue.string)) }),
                          app: step["app"]?.stringValue ?? commandApp)
        case .target:
            TargetField(target: Binding(get: { step.target ?? Target() }, set: { step.target = $0 }), app: step["app"]?.stringValue ?? commandApp)
        case .command:
            Picker("Command", selection: Binding(get: { step[param.key]?.stringValue ?? "" }, set: { step[param.key] = .string($0) })) {
                Text("Choose…").tag("")
                ForEach(model.library.commands.values.map(\.value).sorted { $0.name < $1.name }, id: \.id) { Text($0.name).tag($0.id) }
            }.labelsHidden()
        case .deck:
            Picker("Deck", selection: Binding(get: { step[param.key]?.stringValue ?? "" }, set: { step[param.key] = .string($0) })) {
                Text("Choose…").tag("")
                let decks = model.library.decks.values.map(\.value).sorted { $0.name < $1.name }
                if let cur = step[param.key]?.stringValue, !cur.isEmpty, !decks.contains(where: { $0.id == cur }) { Text("\(cur) (not found)").tag(cur) }
                ForEach(decks, id: \.id) { d in Text(d.parentID == nil ? d.name : "  \(d.name)").tag(d.id) }
                if step.action == "deck.show", !model.library.surfaces.isEmpty {
                    Section("Surfaces, on phones") {
                        ForEach(model.library.sortedSurfaces) { s in Text(s.name).tag("surface:" + s.id) }
                    }
                }
            }.labelsHidden()
        case .streamDeck:
            Picker("Stream Deck or phone", selection: Binding(get: { step[param.key]?.stringValue ?? "" }, set: { step[param.key] = $0.isEmpty ? nil : .string($0) })) {
                Text("Every Stream Deck and phone").tag("")
                let names = Array(Set(model.streamDecks.map { model.name(of: $0) } + (model.workspace.server?.connectedDevices.map(\.name) ?? []))).sorted()
                if let cur = step[param.key]?.stringValue, !cur.isEmpty, !names.contains(cur) { Text("\(cur) (not connected)").tag(cur) }
                ForEach(names, id: \.self) { Text($0).tag($0) }
            }.labelsHidden()
        case .steps:
            NestedSteps(steps: Binding(get: { step.nested(param.key) }, set: { step[param.key] = .array($0.map { .object($0.json) }) }))
        case .condition, .json:
            JSONField(value: Binding(get: { step[param.key] }, set: { step[param.key] = $0 }))
        }
    }

    func chooseFile() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        if panel.runModal() == .OK, let url = panel.url {
            step[param.key] = .string(url.path.replacingOccurrences(of: NSHomeDirectory(), with: "~"))
        }
    }
}

/// Steps inside an if, repeat, for each or try block.
struct NestedSteps: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p
    @Binding var steps: [Step]
    @State private var picking = false
    @State private var editing: UUID?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(steps.enumerated()), id: \.element.id) { i, s in
                HStack {
                    Tag("\(i + 1)")
                    Text(StepDescriber.describe(s)).font(p.mono(12)).foregroundStyle(p.text).lineLimit(1)
                    Spacer()
                    Button { editing = editing == s.id ? nil : s.id } label: { Image(systemName: "slider.horizontal.3") }.buttonStyle(.pbPlain).accessibilityLabel("Edit step")
                    Button { if i > 0 { steps.swapAt(i, i - 1); model.did("Moved up") } } label: { Image(systemName: "arrow.up") }.buttonStyle(.pbPlain).disabled(i == 0).accessibilityLabel("Move up")
                    Button { steps.remove(at: i); model.did("Deleted step \(i + 1)", .removed) } label: { Image(systemName: "trash") }.buttonStyle(.pbPlain).accessibilityLabel("Delete step")
                }
                if editing == s.id, let b = StepInspectorHost.binding(for: s.id, in: $steps) {
                    StepInspector(step: b, commandApp: nil).padding(10)
                        .background(p.background, in: RoundedRectangle(cornerRadius: p.radius))
                }
            }
            Button { picking = true } label: { Label("Add step", systemImage: "plus") }.buttonStyle(.pbSmall)
                .popover(isPresented: $picking) {
                    ActionPicker { name in steps.append(ActionPicker.newStep(name)); picking = false; model.did("Added a step", .added) }.environment(\.palette, p)
                }
        }
        .padding(10)
        .overlay(RoundedRectangle(cornerRadius: p.radius).strokeBorder(p.border))
    }
}

struct JSONField: View {
    @Environment(\.palette) var p
    @Binding var value: JSONValue?
    @State private var text = ""
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            TextEditor(text: $text)
                .font(p.mono(12)).frame(minHeight: 70)
                .scrollContentBackground(.hidden)
                .padding(8).background(p.background, in: RoundedRectangle(cornerRadius: p.radius))
                .overlay(RoundedRectangle(cornerRadius: p.radius).strokeBorder(error == nil ? p.border : p.error))
                .onChange(of: text) { _, t in
                    if t.trimmingCharacters(in: .whitespaces).isEmpty { value = nil; error = nil; return }
                    if let v = try? JSONValue.decode(t) { value = v; error = nil } else { error = "Not valid JSON yet." }
                }
            if let error { Text(error).font(p.ui(12)).foregroundStyle(p.error) }
        }
        .onAppear { text = value.flatMap { try? JSONValue.encodeString($0, pretty: true) } ?? "" }
    }
}

/// Click Record, then press the shortcut.
struct KeyRecorder: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p
    @Binding var value: String
    @State private var recording = false
    @State private var monitor: Any?

    var body: some View {
        HStack {
            PBTextField("cmd+shift+n", text: $value, mono: true).named("Shortcut")
            Button(recording ? "Press keys…" : "Record") { recording ? stop() : start() }.buttonStyle(.pbSmall)
        }
        .onDisappear { stop() }
    }

    func start() {
        recording = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { e in
            guard let name = SyntheticInput.keyName(for: Int(e.keyCode)) else { return e }
            var mods = Set<KeyChord.Modifier>()
            if e.modifierFlags.contains(.command) { mods.insert(.cmd) }
            if e.modifierFlags.contains(.shift) { mods.insert(.shift) }
            if e.modifierFlags.contains(.option) { mods.insert(.opt) }
            if e.modifierFlags.contains(.control) { mods.insert(.ctrl) }
            value = KeyChord(name, mods).description
            stop()
            return nil
        }
    }

    func stop() {
        if let m = monitor { NSEvent.removeMonitor(m) }
        monitor = nil
        recording = false
    }
}

/// Bundle ID with a menu of running apps.
/// An app by name: the one chosen, your DAWs and running apps, with their icons. The bundle ID is under
/// Advanced, for an app that isn't running.
struct AppField: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p
    @Binding var value: String
    let placeholder: String
    @State private var advanced = false
    /// "Any app" where no app is a choice; otherwise a prompt.
    var emptyLabel: String { placeholder.contains(".") ? "Choose an app" : placeholder }

    var choices: [AppChoices.Choice] {
        let running = NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular && $0.bundleIdentifier != nil }
            .map { (bundleID: $0.bundleIdentifier!, name: $0.localizedName ?? $0.bundleIdentifier!) }
        return AppChoices.list(current: value.isEmpty ? nil : value, daws: model.prefs.daws, running: running)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Menu {
                    if !value.isEmpty { Button(emptyLabel) { value = "" }; Divider() }
                    ForEach(choices, id: \.self) { c in
                        Button { value = c.bundleID } label: {
                            if let icon = AppField.icon(c.bundleID) { Image(nsImage: icon) }
                            Text(c.name)
                        }
                    }
                } label: {
                    HStack(spacing: 6) {
                        if !value.isEmpty, let icon = AppField.icon(value) { Image(nsImage: icon) }
                        Text(value.isEmpty ? emptyLabel : AppNames.display(value)).font(p.ui(14)).foregroundStyle(value.isEmpty ? p.muted : p.text)
                        Image(systemName: "chevron.down").font(.system(size: 9, weight: .bold)).foregroundStyle(p.muted)
                    }
                }
                .pbMenu()
                .accessibilityLabel(value.isEmpty ? "App: \(emptyLabel)" : "App: \(AppNames.display(value))")
                Spacer()
                Button(advanced ? "Hide ID" : "Advanced") { advanced.toggle() }.buttonStyle(.pbSmall)
            }
            if advanced { PBTextField(placeholder, text: $value, mono: true).named("App ID") }
        }
    }

    static func icon(_ bundleID: String) -> NSImage? {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return nil }
        let image = NSWorkspace.shared.icon(forFile: url.path)
        image.size = NSSize(width: 16, height: 16)
        return image
    }
}

/// "Track > New..." with a picker that reads the app's real menus.
struct MenuPathField: View {
    @Environment(\.palette) var p
    @Binding var path: [String]
    let app: String?
    @State private var all: [[String]] = []
    @State private var filter = ""
    @State private var showing = false

    var body: some View {
        HStack {
            PBTextField("Track > New...", text: Binding(get: { path.joined(separator: " > ") },
                                                         set: { path = $0.components(separatedBy: ">").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty } })).named("Menu item")
            Button("Browse") { load(); showing = true }.buttonStyle(.pbSmall).disabled(app == nil)
                .popover(isPresented: $showing) {
                    VStack(alignment: .leading) {
                        PBTextField("Filter menus", text: $filter)
                        if all.isEmpty { Muted("Open \(app.map(AppNames.display) ?? "the app") first. Menus are read from the running app.", size: 13) }
                        List(all.filter { filter.isEmpty || $0.joined(separator: " ").localizedCaseInsensitiveContains(filter) }, id: \.self) { item in
                            Button(item.joined(separator: " > ")) { path = item; showing = false }.buttonStyle(.pbPlain)
                        }
                    }
                    .padding(12).frame(width: 420, height: 420)
                }
        }
    }

    func load() {
        guard let app, let running = MacActions.running(app), AXIsProcessTrusted() else { all = []; return }
        all = AXMenu.allPaths(in: AXNode.app(pid: running.processIdentifier))
    }
}

/// Role, label and window, with Pick on screen.
struct TargetField: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p
    @Binding var target: Target
    let app: String?
    @State private var countdown = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Picker("Role", selection: Binding(get: { target.role ?? "" }, set: { target.role = $0.isEmpty ? nil : $0 })) {
                    Text("Any").tag("")
                    ForEach(["button", "popUpButton", "checkBox", "radioButton", "textField", "slider", "staticText", "menuButton", "row"], id: \.self) {
                        Text(Target.friendlyRole($0)).tag($0)
                    }
                }.labelsHidden().frame(maxWidth: 160)
                PBTextField("Label", text: Binding(get: { target.label ?? "" }, set: { target.label = $0.isEmpty ? nil : $0 }))
            }
            HStack {
                PBTextField("Window title (optional)", text: Binding(get: { target.window ?? "" }, set: { target.window = $0.isEmpty ? nil : $0 }))
                PBTextField("Inside (optional), such as Vocal - * Track", text: Binding(get: { target.within ?? "" }, set: { target.within = $0.isEmpty ? nil : $0 }))
            }
            HStack {
                PBTextField("Identifier (optional)", text: Binding(get: { target.identifier ?? "" }, set: { target.identifier = $0.isEmpty ? nil : $0 }), mono: true)
                PBTextField("Match #", text: Binding(get: { target.index.map(String.init) ?? "" }, set: { target.index = Int($0) }), mono: true).frame(width: 90)
            }
            HStack {
                Button(countdown > 0 ? "Hover over it… \(countdown)" : "Pick on screen") { pick() }.buttonStyle(.pbSmall).disabled(countdown > 0)
                if let path = target.path { Text("Path \(path.map(String.init).joined(separator: "."))").font(p.mono(11)).foregroundStyle(p.muted) }
                Spacer()
                Text(target.plainDescription).font(p.ui(12)).foregroundStyle(p.muted).lineLimit(1)
            }
        }
    }

    /// Gives three seconds to move the pointer over the control, then reads what's under it.
    func pick() {
        guard AXIsProcessTrusted() else { model.ask(for: .accessibility); return }
        countdown = 3
        Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { t in
            countdown -= 1
            if countdown <= 0 {
                t.invalidate()
                if let picked = UIInspector.element(at: NSEvent.mouseLocation) {
                    target = InspectorSnippet.refine(UIInspector.target(for: picked), ancestors: UIInspector.ancestors(of: picked))
                    model.did("Picked \(target.plainDescription)")
                } else {
                    model.toast = "There was nothing to pick under the pointer. Try again over a button or field."
                }
            }
        }
    }
}

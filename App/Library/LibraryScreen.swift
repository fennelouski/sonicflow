import SwiftUI
import AppKit
import UniformTypeIdentifiers
import Engine
import struct Engine.LibraryItem
import Core
import ScriptAPI
import Actions

/// Console layout for the library: list on the left, the selected command on the right.
struct LibraryScreen: View {
    var body: some View {
        GeometryReader { geo in LibraryColumns(ideal: LibraryColumns.ideal(in: geo.size.width)) }
    }
}

/// The list and the editor, with a line between them to drag. Not an HSplitView, which slides under the title bar when it
/// fills the window's height.
struct LibraryColumns: View {
    @Environment(\.palette) var p
    /// The list's width until the line is dragged.
    let ideal: CGFloat
    /// The list's width in the Library screen, before any dragging.
    static func ideal(in width: CGFloat) -> CGFloat { min(340, max(250, width * 0.3)) }

    @State private var dragged: CGFloat?
    @State private var start: CGFloat?

    var width: CGFloat { dragged ?? ideal }

    var body: some View {
        HStack(spacing: 0) {
            LibraryList().frame(width: width)
            Rectangle().fill(p.border).frame(width: 1)
                .overlay {
                    Color.clear.frame(width: 9).contentShape(Rectangle())
                        .onHover { if $0 { NSCursor.resizeLeftRight.push() } else { NSCursor.pop() } }
                        .gesture(DragGesture(minimumDistance: 1, coordinateSpace: .global)
                            .onChanged { g in
                                if start == nil { start = width }
                                dragged = min(380, max(230, (start ?? width) + g.translation.width))
                            }
                            .onEnded { _ in start = nil })
                }
                .zIndex(1)
                .accessibilityElement()
                .accessibilityLabel("Width of the command list")
                .accessibilityValue("\(Int(width)) points")
                .accessibilityAdjustableAction { way in dragged = min(380, max(230, width + (way == .increment ? 20 : -20))) }
            CommandDetail().frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

enum LayerFilter: String, CaseIterable { case all = "All", personal = "Mine", team = "Team", packs = "Packs" }

struct LibraryList: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p
    @Environment(\.openWindow) var openWindow
    @State private var query = ""
    @State private var filter: LayerFilter = .all
    @State private var pastingSoundFlow = false
    /// Search inside commands' steps and scripts, not just their names.
    @State private var inCode = false
    @State private var searchFocused = false

    func move(_ by: Int, in items: [LibraryItem<Command>], _ scroller: ScrollViewProxy) {
        guard !items.isEmpty else { return }
        let i = items.firstIndex { $0.value.id == model.selectedCommandID }.map { $0 + by } ?? (by > 0 ? 0 : items.count - 1)
        let id = items[max(0, min(items.count - 1, i))].value.id
        model.selectedCommandID = id
        scroller.scrollTo(id)
    }

    /// Where the query appears inside each command, when searching steps and code.
    var codeHits: [String: [CodeHit]] {
        _ = model.libraryVersion
        guard inCode, !query.trimmingCharacters(in: .whitespaces).isEmpty else { return [:] }
        return Dictionary(grouping: model.library.searchCode(query), by: \.commandID)
    }

    var items: [LibraryItem<Command>] {
        _ = model.libraryVersion
        let all = model.library.commands.values.filter { item in
            switch filter {
            case .all: return true
            case .personal: return item.layer == .personal
            case .team: if case .team = item.layer { return true }; return false
            case .packs: if case .pack = item.layer { return true }; return false
            }
        }
        if inCode && !query.isEmpty {
            let hits = codeHits
            return all.filter { hits[$0.value.id] != nil }.sorted { $0.value.name.lowercased() < $1.value.name.lowercased() }
        }
        if query.isEmpty { return all.sorted { ($0.value.favorite ? 0 : 1, $0.value.name.lowercased()) < ($1.value.favorite ? 0 : 1, $1.value.name.lowercased()) } }
        return all.compactMap { item -> (Int, LibraryItem<Command>)? in
            let text = ([item.value.name] + item.value.tags + [item.value.app.map(AppNames.display) ?? ""]).joined(separator: " ")
            return FuzzyMatch.score(query, text).map { ($0, item) }
        }.sorted { $0.0 > $1.0 }.map(\.1)
    }

    var body: some View {
        let symbols = model.commandSymbols
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                PageTitle(eyebrow: nil, title: "Library", art: .library)
                Spacer()
                Menu {
                    Button("New macro") { _ = model.newCommand() }
                    Button("New script") { _ = model.newCommand(kind: .script(source: "")) }
                    Menu("Start from") {
                        Section("Macros") {
                            ForEach(CommandTemplates.all) { t in
                                Button(t.title) { _ = model.newCommand(from: t) }.help(t.summary)
                            }
                        }
                        Section("Scripts") {
                            ForEach(ScriptTemplate.all) { t in
                                Button(t.title) { _ = model.newCommand(from: t) }.help(t.summary)
                            }
                        }
                    }
                    Divider()
                    Button("Import AppleScript…") { importAppleScript() }
                    Button("Paste SoundFlow script…") { pastingSoundFlow = true }
                    if !query.isEmpty && !items.isEmpty {
                        Button("Make a deck from the \(items.count) shown") { model.makeDeck(from: items.map(\.value), name: query) }
                    }
                    Button("Browse packs…") { model.screen = .packs }
                    Button("Import pack…") { importPack() }
                    Divider()
                    Button("UI inspector") { openWindow(id: "inspector") }
                } label: { MenuLabel("New", icon: "plus") }
                .pbMenu()
            }
            VStack(alignment: .leading, spacing: 6) {
                PBTextField(inCode ? "Such as Bounce Mix" : "Search \(model.library.commands.count) commands", text: $query, icon: "magnifyingglass", focused: $searchFocused).named(inCode ? "Search inside commands" : "Search commands")
                    .onChange(of: model.librarySearchRequest) { searchFocused = true }
                    .accessibilityLabel("Search commands")
                CheckRow("Look inside steps and code", isOn: $inCode)
                    .help("Find a menu item, control, key or script line inside your commands, such as after a DAW update renames a menu item.")
            }
            ChoiceRow(options: LayerFilter.allCases, selection: $filter, fills: true, name: "Show") { $0.rawValue }
            ScrollViewReader { scroller in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 1) {
                    ForEach(items, id: \.value.id) { item in
                        VStack(alignment: .leading, spacing: 2) {
                            CommandRow(item: item, selected: model.selectedCommandID == item.value.id, symbol: AppModel.symbol(for: item.value, in: symbols))
                            ForEach(Array((codeHits[item.value.id] ?? []).prefix(3).enumerated()), id: \.offset) { _, hit in
                                Text("\(hit.location): \(hit.snippet)").font(p.mono(11)).foregroundStyle(p.muted).lineLimit(1)
                                    .padding(.leading, 48).padding(.trailing, 10).padding(.bottom, 4)
                            }
                        }
                            .onPress(radius: p.radius) { model.selectedCommandID = item.value.id }
                            .accessibilityAction { model.selectedCommandID = item.value.id }
                            .accessibilityAction(named: "Run") { model.run(item.value.id) }
                            .accessibilityAction(named: "Dry run") { model.run(item.value.id, dryRun: true) }
                            .id(item.value.id)
                            .contextMenu {
                                Button("Run") { model.run(item.value.id) }
                                Button("Dry run") { model.run(item.value.id, dryRun: true) }
                                Button("Duplicate") { duplicate(item.value) }
                                ForEach(item.value.tags.filter { !["imported", "soundflow", "applescript"].contains($0) }, id: \.self) { tag in
                                    Button("Make a deck from #\(tag)") {
                                        let tagged = model.library.commands.values.map(\.value).filter { $0.tags.contains(tag) }
                                            .sorted { $0.name.lowercased() < $1.name.lowercased() }
                                        model.makeDeck(from: tagged, name: DeckGenerator.name(forTag: tag), tag: tag)
                                    }
                                }
                                if case .personal = item.layer, let team = model.library.teams.first {
                                    Button("Propose to \(team.name)") { promote(item.value.id, team.name) }
                                }
                                Divider()
                                Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([item.url]) }
                                if item.layer == .personal { Button("Delete", role: .destructive) { model.delete(commandID: item.value.id) } }
                            }
                    }
                    if items.isEmpty {
                        Muted(query.isEmpty ? "No commands yet. Make one, or install a starter pack from Help." : inCode ? "No command has \"\(query)\" in its steps or code." : "No commands match \"\(query)\".", size: 13)
                            .padding(.vertical, 20)
                    }
                }
            }
            .fadedFoot()
            // The list works from the keyboard: up and down move the selection, Return runs, Space dry-runs.
            .focusable()
            .onKeyPress(.downArrow) { move(1, in: items, scroller); return .handled }
            .onKeyPress(.upArrow) { move(-1, in: items, scroller); return .handled }
            .onKeyPress(.return) { if let id = model.selectedCommandID { model.run(id) }; return .handled }
            .onKeyPress(.space) { if let id = model.selectedCommandID { model.run(id, dryRun: true) }; return .handled }
            .onChange(of: searchFocused) { _, focused in if !focused, model.selectedCommandID == nil { model.selectedCommandID = items.first?.value.id } }
            .accessibilityLabel("Commands")
            }
        }
        .padding(.horizontal, 14).padding(.top, 14)
        .washed(.amber, over: p.background)
        .onChange(of: model.pendingAppleScriptImport) { _, v in if v { model.pendingAppleScriptImport = false; importAppleScript() } }
        .onAppear {
            // Onboarding sets these before the library is on screen, so onChange alone would miss them.
            if model.pendingSoundFlowImport { model.pendingSoundFlowImport = false; pastingSoundFlow = true }
            if model.pendingAppleScriptImport { model.pendingAppleScriptImport = false; importAppleScript() }
        }
        .sheet(isPresented: $pastingSoundFlow) {
            VStack(alignment: .leading, spacing: 14) {
                SoundFlowImportView(source: "", name: "", editable: true)
            }
            .padding(28).frame(width: 640).background(p.background)
        }
    }

    func duplicate(_ c: Command) {
        var copy = c
        copy.id = IDGenerator.make()
        copy.name = c.name + " copy"
        model.save(copy, saying: "Made \(copy.name)", .added)
        model.selectedCommandID = copy.id
    }

    func promote(_ id: String, _ team: String) {
        guard let config = model.library.teams.first(where: { $0.name == team }) else { return }
        do {
            if config.role == .member, let c = model.library.command(id) {
                // Members propose; an editor or admin approves it on the Team screen.
                try Teams.propose(c, to: config, model: model)
                model.did("Sent to \(team) for review")
            } else {
                try model.library.promote(commandID: id, toTeam: team)
                model.did("Moved to \(team)")
            }
            model.reload()
        } catch { model.toast = "Couldn't propose it: \(error.localizedDescription)" }
    }

    func importAppleScript() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [UTType(filenameExtension: "applescript") ?? .plainText, .plainText]
        panel.allowsMultipleSelection = true
        panel.message = "Choose AppleScripts saved as text. Common System Events steps become native steps."
        guard panel.runModal() == .OK else { return }
        var made = 0, kept = 0
        for url in panel.urls {
            guard let text = try? String(contentsOf: url, encoding: .utf8) else { continue }
            let r = AppleScriptImport.convert(text, name: url.deletingPathExtension().lastPathComponent)
            model.save(r.command)
            model.selectedCommandID = r.command.id
            made += r.converted; kept += r.kept
        }
        model.did("Imported \(panel.urls.count) script\(panel.urls.count == 1 ? "" : "s"): \(made) steps converted, \(kept) kept as AppleScript", .added)
    }

    func importPack() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [UTType(filenameExtension: PackIO.fileExtension) ?? .zip, .zip]
        panel.canChooseDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        model.pendingOpen = url
    }
}

struct CommandRow: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p
    let item: LibraryItem<Command>
    let selected: Bool
    var symbol = "list.bullet"

    var body: some View {
        Hover { row(hovering: $0) }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }

    func row(hovering: Bool) -> some View {
        let c = item.value
        return HStack(spacing: 10) {
            IconTile(symbol: symbol)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 5) {
                    Text(c.name).font(p.ui(13.5, selected ? .semibold : .medium)).foregroundStyle(p.text).lineLimit(2)
                    if c.favorite { Image(systemName: "star.fill").font(.system(size: 9)).foregroundStyle(p.accent).accessibilityLabel("Favorite") }
                }
                Text(detail(c)).font(p.ui(12)).foregroundStyle(p.muted).lineLimit(1)
            }
            Spacer(minLength: 4)
            if model.library.needsReview(c) { Tag("Review", .accent) }
            // Pack commands are most of a new library, so only what's unusual gets a tag: the Packs filter finds the rest.
            switch item.layer {
            case .team(let name): Tag(item.overridesTeam ? "Override" : name)
            case .pack: EmptyView()
            case .personal: if item.overridesTeam { Tag("Override") }
            }
            if let last = model.runs.first(where: { $0.commandID == c.id }) {
                RunMark(status: last.status)
                    .accessibilityLabel(last.status == .failed ? "Last run failed" : "Last run: \(statusText(last.status))")
            }
        }
        .padding(.horizontal, 10).padding(.vertical, 7 * p.spacing)
        .selectedBlock(selected, hovering: hovering)
        .contentShape(Rectangle())
    }

    func detail(_ c: Command) -> String {
        [c.app.map(AppNames.display), c.kind.isScript ? "script" : "\(c.steps.count) step\(c.steps.count == 1 ? "" : "s")"]
            .compactMap { $0 }.joined(separator: ", ")
    }
}

// MARK: Detail

struct CommandDetail: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p

    var body: some View {
        VStack(spacing: 0) {
            if model.editorTabs.ids.count > 1 { EditorTabBar() }
            editor
        }
        .background(p.background)
    }

    @ViewBuilder var editor: some View {
        Group {
            if let id = model.selectedCommandID, let item = model.library.commands[id] {
                CommandEditor(original: item.value, layer: item.layer, url: item.url, draft: model.drafts[id].flatMap { $0 == item.value ? nil : $0 })
                    .id("\(id)-\(model.libraryVersion)")
            } else {
                EmptyState(art: .library, title: "Pick a command", text: "Or make a new one. Macros are a list of steps; scripts are JavaScript.") {
                    Button("New macro") { _ = model.newCommand() }.buttonStyle(.pbPrimary)
                    Button("New script") { _ = model.newCommand(kind: .script(source: "")) }.buttonStyle(.pb)
                    Menu {
                        ForEach(ScriptTemplate.all) { t in
                            Button(t.title) { _ = model.newCommand(from: t) }.help(t.summary)
                        }
                    } label: { MenuLabel("Start from a script") }.pbMenu()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(p.background)
    }
}

/// The commands open in the editor, as tabs. A dot marks unsaved changes; closing a tab with them asks first.
struct EditorTabBar: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p

    var body: some View {
        let _ = model.libraryVersion
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 2) {
                ForEach(model.editorTabs.ids, id: \.self) { id in
                    if let c = model.library.command(id) { tab(c) }
                }
            }.padding(.horizontal, 12).padding(.top, 8)
        }
        .background(p.sidebar)
        .overlay(alignment: .bottom) { Rectangle().fill(p.border).frame(height: 1) }
    }

    func tab(_ c: Command) -> some View {
        let on = model.selectedCommandID == c.id
        let unsaved = model.drafts[c.id] != nil
        return HStack(spacing: 6) {
            if unsaved { Circle().fill(p.accent).frame(width: 6, height: 6).accessibilityLabel("Unsaved changes") }
            Text(model.drafts[c.id]?.name ?? c.name).font(p.ui(13, on ? .semibold : .regular)).foregroundStyle(on ? p.text : p.muted).lineLimit(1)
            Button { close(c.id) } label: { Image(systemName: "xmark").font(.system(size: 9, weight: .semibold)) }
                .buttonStyle(.pbPlain).foregroundStyle(p.muted).help("Close tab").accessibilityLabel("Close \(c.name)")
        }
        .padding(.horizontal, 12).frame(height: 32).frame(maxWidth: 220)
        .background(on ? p.background : .clear, in: UnevenRoundedRectangle(topLeadingRadius: p.radius, topTrailingRadius: p.radius))
        .contentShape(Rectangle())
        .onPress(radius: p.radius) { model.selectedCommandID = c.id }
        .contextMenu {
            Button("Close tab") { close(c.id) }
            Button("Close other tabs") { closeOthers(c.id) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }

    func close(_ id: String) {
        if model.drafts[id] != nil, !confirmDiscard([id]) { return }
        model.drafts[id] = nil
        let next = model.editorTabs.close(id)
        if model.selectedCommandID == id { model.selectedCommandID = next }
    }

    func closeOthers(_ id: String) {
        let others = model.editorTabs.ids.filter { $0 != id && model.drafts[$0] != nil }
        if !others.isEmpty, !confirmDiscard(others) { return }
        for o in others { model.drafts[o] = nil }
        model.editorTabs.closeOthers(than: id)
        model.selectedCommandID = id
    }

    func confirmDiscard(_ ids: [String]) -> Bool {
        let alert = NSAlert()
        alert.messageText = ids.count == 1 ? "Close \(model.library.command(ids[0])?.name ?? "this command") without saving?"
                                           : "Close \(ids.count) commands without saving?"
        alert.informativeText = "Your changes since the last save will be lost."
        alert.addButton(withTitle: "Close without saving")
        alert.addButton(withTitle: "Cancel")
        return alert.runModal() == .alertFirstButtonReturn
    }
}

enum EditorTab: String, CaseIterable { case steps = "Steps", inputs = "Inputs", settings = "Settings", history = "History" }

struct CommandEditor: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p
    let original: Command
    let layer: Layer
    let url: URL
    @State private var command: Command
    @State private var selectedStep: UUID?
    @State private var tab: EditorTab = .steps
    @State private var stepper = StepThrough()
    @State private var lastRunID: String?
    @State private var addingShortcut = false
    @State private var added: String?

    init(original: Command, layer: Layer, url: URL, draft: Command? = nil) {
        self.original = original; self.layer = layer; self.url = url
        _command = State(initialValue: draft ?? original)
    }

    var dirty: Bool { command != original }
    var locked: Bool {
        if case .pack = layer { return true }
        if case .team = layer, let team = model.library.teams.first, team.role == .member { return true }
        return false
    }

    /// The run for this command that's going on now, or the last one.
    var liveRun: RunRecord? {
        model.running.first { $0.commandID == command.id } ?? model.runs.first { $0.commandID == command.id && $0.id == lastRunID }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header.padding(.horizontal, 24).padding(.top, 14).padding(.bottom, 8)
            TabStrip(options: EditorTab.allCases, selection: $tab) { $0.rawValue }.padding(.horizontal, 24)
            if stepper.pending != nil { stepThroughBar.padding(.horizontal, 24).padding(.top, 12) }
            switch tab {
            case .steps:
                if case .script(let source) = command.kind {
                    if !model.prefs.editorTourDone, model.editorTour == nil, !locked, source.trimmingCharacters(in: .whitespacesAndNewlines).count < 40 {
                        EditorTourOffer(kind: .script).padding(.horizontal, 24).padding(.top, 12)
                    }
                    ScriptEditor(source: Binding(get: { if case .script(let s) = command.kind { return s }; return "" },
                                                 set: { command.kind = .script(source: $0) }), locked: locked, app: command.app, run: liveRun, inputKeys: command.inputs.map(\.key),
                                 commandName: command.name, stepper: stepper)
                } else {
                    // {{names}} that nothing sets, such as a typo of an input: shown above the steps.
                    let unknown = VariableScope.unknown(in: command, extra: Set(model.host.machineVariables().keys))
                    if !unknown.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            ForEach(Array(unknown.prefix(3).enumerated()), id: \.offset) { _, u in
                                Row { Tag("Variable", .accent); Muted(u.message.prefix(1).uppercased() + u.message.dropFirst(), size: 12) }
                            }
                        }
                        .padding(.horizontal, 24).padding(.vertical, 8)
                    }
                    if !model.prefs.editorTourDone, model.editorTour == nil, !locked, command.steps.count <= 1 {
                        EditorTourOffer().padding(.horizontal, 24).padding(.top, 12)
                    }
                    stepPanes { stacked in
                        StepList(steps: $command.steps, selection: $selectedStep, run: liveRun, locked: locked, app: command.app,
                                 runFrom: { runNow(from: $0) })
                            .frame(minWidth: 280, minHeight: 160)
                            .tourSpot(.steps)
                        // Under the steps it takes half their height, so there it waits until a step is picked.
                        if !stacked || selectedStep != nil || model.editorTour != nil {
                            StepInspectorHost(steps: $command.steps, selection: selectedStep, commandApp: command.app, locked: locked)
                                .frame(minWidth: 280, idealWidth: 320, minHeight: 160)
                                .tourSpot(.inspector)
                        }
                    }
                }
            case .inputs:
                if locked { LockedInputsView(command: command) } else { InputsEditor(inputs: $command.inputs, presets: $command.presets, commandID: command.id) }
            case .settings: CommandSettings(command: $command).disabled(locked)
            case .history: CommandHistory(command: command)
            }
        }
        .washed(SymbolHue.of(symbol), over: p.background)
        .sheet(isPresented: $addingShortcut) {
            AddShortcutSheet(command: command) { addingShortcut = false; added = $0 }.environment(\.palette, p)
        }
        .onAppear { takePendingStepThrough(); takePendingStepFocus() }
        // Unsaved edits are kept by tab, so switching to another command and back keeps them.
        .onChange(of: command) { model.drafts[original.id] = dirty && !locked ? command : nil }
        .onChange(of: command.steps.count) { old, new in if new > old { model.tour(.stepAdded) } }
        .onChange(of: selectedStep) { if selectedStep != nil { model.tour(.stepSelected) } }
        .onChange(of: model.runs.first?.id) {
            if let r = model.runs.first, r.dryRun, r.commandID == command.id, r.status != .running { model.tour(.dryRunFinished) }
        }
        .editorTourOverlay()
        .onChange(of: model.pendingStepThrough) { takePendingStepThrough() }
        .onChange(of: model.pendingStepFocus?.step) { takePendingStepFocus() }
    }

    /// Troubleshooting's "Open the step" selects the step that failed.
    func takePendingStepFocus() {
        guard let focus = model.pendingStepFocus, focus.commandID == command.id else { return }
        model.pendingStepFocus = nil
        tab = .steps
        if command.steps.indices.contains(focus.step) { selectedStep = command.steps[focus.step].id }
    }

    /// Troubleshooting's "Step through" opens this editor and starts here.
    func takePendingStepThrough() {
        guard model.pendingStepThrough == command.id else { return }
        model.pendingStepThrough = nil
        runNow(step: true)
    }

    /// The steps beside the selected step's settings, or above them where the editor is narrow.
    func stepPanes<Content: View>(@ViewBuilder _ panes: @escaping (_ stacked: Bool) -> Content) -> some View {
        GeometryReader { geo in
            if geo.size.width < 580 { VSplitView { panes(true) } } else { HSplitView { panes(false) } }
        }
    }

    /// The icon the command has in the list.
    var symbol: String { AppModel.symbol(for: command, in: model.commandSymbols) }

    var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            if layer != .personal { GroupLabel(layerLabel) }
            HStack(spacing: 8) {
                IconTile(symbol: symbol, size: 38 * p.textScale).padding(.trailing, 4)
                ThemedField("Name", text: $command.name, size: 22, weight: .semibold).named("Command name").disabled(locked)
                Button { command.favorite.toggle(); save(saying: command.favorite ? "Added to favorites" : "Removed from favorites") } label: {
                    Image(systemName: command.favorite ? "star.fill" : "star").foregroundStyle(command.favorite ? p.accent : p.muted)
                }
                .buttonStyle(.pbPlain).disabled(locked)
                .help(command.favorite ? "Remove from favorites" : "Add to favorites")
                .accessibilityLabel(command.favorite ? "Remove from favorites" : "Add to favorites")
                if dirty {
                    Button("Revert") { command = original; model.did("Back to the saved version", .undone) }.buttonStyle(.pb)
                    Button("Save") { save() }.buttonStyle(.pbPrimary).keyboardShortcut("s").tourSpot(.save)
                }
                Menu {
                    Button("Dry run") { runNow(dry: true) }
                    Button("Step through") { runNow(step: true) }
                    if case .macro = command.kind {
                        Divider()
                        Button("Make a script copy") { makeScriptCopy() }
                    }
                    if model.library.needsReview(command) { Button("Approve shell and AppleScript steps") { approve() } }
                } label: { MenuLabel("Test") }.pbMenu().tourSpot(.runMenu)
                Button { runNow() } label: { Label("Run", systemImage: "play.fill") }.buttonStyle(.pbPrimary).keyboardShortcut("r")
            }
            triggerChips
        }
    }

    /// How this command is started, under its name: each trigger and deck key as a chip that opens it, then ways to add one.
    var triggerChips: some View {
        let uses = model.library.usedBy(command.id).filter { if case .command = $0 { return false }; return true }
        return FlowRows(spacing: 6) {
            if !uses.isEmpty { Text("Starts from").font(p.ui(12)).foregroundStyle(p.muted) }
            ForEach(uses.prefix(uses.count > 5 ? 4 : 5), id: \.self) { ref in
                Button {
                    if case .deck = ref { model.screen = .decks } else { model.screen = .triggers }
                } label: {
                    Label(chipText(ref), systemImage: chipIcon(ref)).font(p.ui(12, .medium)).lineLimit(1)
                        .padding(.horizontal, 9).frame(minHeight: 24)
                        .background(RaisedFill(top: p.raisedTop, fill: p.raised, radius: p.cardCorner))
                }
                .buttonStyle(.pbPlain).foregroundStyle(p.text)
                .help("Open \(ref.display)")
            }
            if uses.count > 5 {
                Menu {
                    ForEach(uses.dropFirst(4), id: \.self) { ref in
                        Button(chipText(ref)) { if case .deck = ref { model.screen = .decks } else { model.screen = .triggers } }
                    }
                } label: { Text("\(uses.count - 4) more").font(p.ui(12, .medium)).padding(.horizontal, 4).frame(minHeight: 24) }
                .menuStyle(.button).buttonStyle(.pbPlain).menuIndicator(.hidden).fixedSize().foregroundStyle(p.muted)
            }
            if let added { Muted(added, size: 12) }
            // Together, so one never wraps onto a row alone.
            HStack(spacing: 6) {
            Button { addingShortcut = true } label: {
                Label("Shortcut", systemImage: "plus").font(p.ui(12, .medium)).padding(.horizontal, 4).frame(minHeight: 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.pbPlain).foregroundStyle(p.accent).help("Add a keyboard shortcut for this command")
            Menu {
                ForEach(model.library.sortedDecks) { deck in
                    Button(deck.firstFreePosition == nil ? "\(deck.name) (full)" : deck.name) { addToDeck(deck) }
                        .disabled(deck.firstFreePosition == nil)
                }
            } label: {
                Label("Deck key", systemImage: "plus").font(p.ui(12, .medium))
            }
            .menuStyle(.button).buttonStyle(.pbPlain).menuIndicator(.hidden).fixedSize().foregroundStyle(p.accent).help("Put this command on a deck's first free key")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Triggers and deck keys")
    }

    func chipText(_ ref: Library.Reference) -> String {
        switch ref {
        case .deck(_, let name, let pos): return "\(name), key \(pos + 1)"
        case .trigger(let t): return t.input.displayName
        case .command(_, let name): return name
        }
    }

    func chipIcon(_ ref: Library.Reference) -> String {
        switch ref {
        case .deck: return "square.grid.3x3"
        case .trigger(let t):
            switch t.input {
            case .hotkey: return "keyboard"
            case .midi: return "pianokeys"
            case .osc: return "dot.radiowaves.left.and.right"
            case .streamDeck: return "square.grid.3x3"
            case .surface: return "iphone"
            case .keypad: return "square.grid.2x2"
            case .schedule: return "clock"
            case .fileAdded: return "doc.badge.plus"
            case .appEvent: return "app"
            case .system: return "desktopcomputer"
            }
        case .command: return "arrow.turn.down.right"
        }
    }

    var layerLabel: String {
        switch layer {
        case .personal: return "Personal command"
        case .team(let t): return "Team command · \(t)"
        case .pack: return "From \(model.layerName(layer)) · duplicate to edit"
        }
    }

    var stepThroughBar: some View {
        Card(highlight: p.accent) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    GroupLabel(stepper.stepping ? "Stepping through" : "Paused at a breakpoint")
                    Text("Next: \(stepper.pending?.index ?? ""). \(stepper.pending?.summary ?? "")" + (stepper.pending?.line.map { " (line \($0))" } ?? ""))
                        .font(p.ui(14, .semibold)).foregroundStyle(p.text)
                }
                Spacer()
                if !stepper.breakpoints.isEmpty || !stepper.stepping {
                    Button("Continue") { stepper.proceed() }.buttonStyle(.pbPrimary)
                        .help("Runs on to the next breakpoint, or to the end.")
                }
                Button("Run step") { stepper.stepping = true; stepper.answer(.run) }.buttonStyle(.pb)
                Button("Skip") { stepper.answer(.skip) }.buttonStyle(.pb)
                Button("Stop") { stepper.answer(.stop) }.buttonStyle(.pb)
            }
        }
    }

    func approve() {
        do { try model.library.approve(command); model.reload(); model.did("Approved \(command.name)") }
        catch { model.toast = "Couldn't approve it: \(error.localizedDescription)" }
    }

    /// Puts this command on the deck's first free key.
    func addToDeck(_ deck: Deck) {
        guard let pos = deck.firstFreePosition else { return }
        if dirty && !locked { save() }
        var d = deck
        d.assign(commandID: command.id, label: command.name, at: pos)
        let layer = model.library.decks[d.id]?.layer ?? .personal
        let said = "Added to \(deck.name), key \(pos + 1)"
        if case .pack = layer { model.save(d, layer: .personal, saying: said, .added) } else { model.save(d, layer: layer, saying: said, .added) }
        added = "Added to \(deck.name), key \(pos + 1)."
    }

    /// A new personal command that runs the same steps as a script. This macro stays as it is.
    func makeScriptCopy() {
        var copy = command
        copy.id = IDGenerator.make()
        copy.name = command.name + " (script)"
        copy.kind = .script(source: MacroToScript.convert(command))
        copy.steps = []
        copy.version = 1
        model.save(copy, saying: "Made \(copy.name). The macro is unchanged.", .added)
        model.selectedCommandID = copy.id
    }

    func save(saying: String? = nil) {
        guard !locked else { return }
        command.version = max(command.version, original.version) + (dirty ? 1 : 0)
        model.save(command, layer: layer, saying: saying)
        model.tour(.saved)
    }

    func runNow(dry: Bool = false, step: Bool = false, from: Int? = nil) {
        if dirty && !locked { save() }
        let gate: (@Sendable (StepRecord) async -> StepDecision)?
        let isScript: Bool = { if case .script = command.kind { return true }; return false }()
        if step || (isScript && !stepper.breakpoints.isEmpty) {
            let stepper = self.stepper
            stepper.stepping = step
            gate = { record in await stepper.gate(record) }
        } else {
            gate = nil
        }
        let engine = model.engine
        let cmd = command
        let reviewed = !locked
        let runID = Binding(get: { lastRunID }, set: { lastRunID = $0 })
        Task.detached {
            let trigger = dry ? "Dry run" : step ? "Step through" : from != nil ? "Run from here" : "Editor"
            let record = await engine.run(cmd, options: RunOptions(dryRun: dry, trigger: trigger,
                                                                    stepGate: gate, reviewed: reviewed, startAtStep: from))
            await MainActor.run { runID.wrappedValue = record.id }
        }
    }
}

/// Lets the editor pause before each step until the person chooses, or, in a script, before a breakpoint's line.
@Observable
final class StepThrough: @unchecked Sendable {
    var pending: StepRecord?
    /// Script lines to pause at. Kept while the editor is open, not saved with the command.
    var breakpoints: Set<Int> = []
    /// True while pausing before every step; Continue turns it off until the next breakpoint.
    var stepping = false
    private var continuation: CheckedContinuation<StepDecision, Never>?

    /// The step gate for a run: pauses where ScriptBreakpoints says to, and runs the rest.
    func gate(_ rec: StepRecord) async -> StepDecision {
        let pause = await MainActor.run { ScriptBreakpoints.shouldPause(line: rec.line, stepping: stepping, breakpoints: breakpoints) }
        return pause ? await wait(rec) : .run
    }

    /// Runs on to the next breakpoint, or to the end.
    func proceed() {
        stepping = false
        answer(.run)
    }

    func wait(_ rec: StepRecord) async -> StepDecision {
        await withCheckedContinuation { c in
            DispatchQueue.main.async {
                self.continuation?.resume(returning: .stop)
                self.continuation = c
                self.pending = rec
            }
        }
    }

    /// Called from the UI.
    func answer(_ d: StepDecision) {
        continuation?.resume(returning: d)
        continuation = nil
        pending = nil
    }
}

/// Record a keyboard shortcut for one command, warning about one already in use.
struct AddShortcutSheet: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p
    let command: Command
    let done: (String?) -> Void
    @State private var chordText = ""
    @State private var onlyInApp = true

    var chord: KeyChord? { KeyChord(parsing: chordText) }
    var scope: TriggerScope { onlyInApp ? command.app.map { .app(bundleID: $0) } ?? .global : .global }
    var conflicts: [Trigger] { chord.map { model.library.hotkeyConflicts($0, scope: scope) } ?? [] }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle("Keyboard shortcut for \(command.name)")
            KeyRecorder(value: $chordText)
            if let app = command.app {
                CheckRow("Only in \(AppNames.display(app))", isOn: $onlyInApp)
            }
            if !model.hotkeysActive {
                HStack {
                    Text("Shortcuts need Input Monitoring. This one is saved, but it won't run until that's on.").font(p.ui(13)).foregroundStyle(p.error)
                    Spacer()
                    Button("Turn on") { model.ask(for: .inputMonitoring); model.startTriggers() }.buttonStyle(.pbSmall)
                }
            }
            ForEach(conflicts) { t in
                Muted("\(chord?.display ?? "") already runs \(model.library.command(t.commandID.split(separator: "#").first.map(String.init) ?? t.commandID)?.name ?? t.commandID). The most specific one wins; change one of them on Triggers.", size: 13)
            }
            HStack {
                Spacer()
                Button("Cancel") { done(nil) }.buttonStyle(.pb).keyboardShortcut(.cancelAction)
                Button("Add") {
                    guard let chord else { return }
                    var all = model.library.triggers
                    all.append(Trigger(input: .hotkey(chord), commandID: command.id, scope: scope))
                    model.saveTriggers(all, saying: "\(chord.display) now runs \(command.name)", .added)
                    done("Shortcut \(chord.display) added.")
                }.buttonStyle(.pbPrimary).disabled(chord == nil).keyboardShortcut(.defaultAction)
            }
        }
        .padding(20).frame(width: 420).background(p.background)
    }
}

import SwiftUI
import AppKit
import UniformTypeIdentifiers
import Engine

/// Deck designer: pick a deck, lay out its grid, assign commands or sub-decks to buttons, and add state rules.
struct DecksScreen: View {
    /// What the panel beside the deck shows.
    enum Panel: String, CaseIterable { case key = "Key", commands = "Commands", deck = "Deck" }

    @Environment(AppModel.self) var model
    @Environment(\.palette) var p
    @State private var draft: Deck?
    @State private var selectedPosition: Int?
    @State private var selectedDial: Int?
    /// The page of dials shown, for Stream Deck + decks with more than four.
    @State private var dialPage = 0
    @State private var dirty = false
    @State private var panel = Panel.commands
    @State private var showList = false
    @State private var history = DeckHistory()
    /// A deck put back by Undo, Redo or choosing a deck, so that change isn't recorded as an edit.
    @State private var restored: Deck?

    var decks: [Deck] { model.library.sortedDecks }

    var body: some View {
        let _ = model.libraryVersion
        GeometryReader { geo in
            let scale = min(1.15, max(1, p.textScale))
            // Too narrow for the list, the deck and the panel: the list becomes a menu over the deck.
            let compact = geo.size.width < 900 * scale
            HStack(spacing: 0) {
                if !compact || draft == nil { list.frame(width: 232 * scale) }
                if let deck = draft {
                    editor(deck, compact: compact).frame(maxWidth: .infinity)
                } else {
                    EmptyState(art: .decks, title: "No deck chosen", text: "Choose one from the list, or make a new one. Decks show on a Stream Deck, on phones and in a window of their own.") {
                        Button("New deck") { newDeck() }.buttonStyle(.pbPrimary)
                    }.frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
        .washed(.blue, over: p.background)
        .onAppear { if draft == nil { select(model.selectedDeckID.flatMap(model.library.deck) ?? decks.first) } }
        // Every change to the deck being edited, from the grid or the inspector, can be undone.
        .onChange(of: draft) { old, new in
            if let r = restored, r == new { restored = nil; return }
            guard let old, let new, old.id == new.id, old != new else { return }
            history.record(old, key: selectedPosition)
        }
    }

    // MARK: List

    var list: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                PageTitle(eyebrow: nil, title: "Decks", art: .decks)
                Spacer()
                Button { newDeck() } label: { Image(systemName: "plus") }.buttonStyle(.pbSmall).accessibilityLabel("New deck")
            }.padding(.horizontal, 20).padding(.top, 14).padding(.bottom, 12)
            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(Deck.outline(decks), id: \.deck.id) { row in deckRow(row.deck, indent: row.depth) }
                }.padding(.horizontal, 10).padding(.bottom, 12)
            }.fadedFoot()
        }
    }

    func deckRow(_ d: Deck, indent: Int) -> some View {
        let on = draft?.id == d.id
        return Button { confirmLeave { select(d) } } label: {
            HStack(spacing: 10) {
                DeckThumbnail(deck: d).environment(\.palette, model.hardwarePalette(p))
                VStack(alignment: .leading, spacing: 1) {
                    Text(d.name).font(p.ui(13.5, on ? .semibold : .medium)).foregroundStyle(p.text).lineLimit(1).minimumScaleFactor(0.75)
                    Text("\(d.rows) × \(d.columns)\(d.app.map { ", \(AppNames.display($0))" } ?? "")").font(p.ui(12)).foregroundStyle(p.muted).lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(.leading, 10 + CGFloat(indent) * 16).padding(.trailing, 10).padding(.vertical, 7 * p.spacing)
            .selectedBlock(on)
            .contentShape(Rectangle())
        }.buttonStyle(.pbPlain)
        .contextMenu {
            Button("Duplicate") { duplicate(d) }
            Button("Delete", role: .destructive) { delete(d) }
        }
    }

    /// The list as a menu, for a narrow window.
    func listMenu(_ deck: Deck) -> some View {
        HStack(spacing: 8) {
            Menu {
                ForEach(Deck.outline(decks), id: \.deck.id) { row in
                    Button(String(repeating: "    ", count: row.depth) + row.deck.name) { confirmLeave { select(row.deck) } }
                }
                Divider()
                Button("Duplicate \(deck.name)") { duplicate(deck) }
                Button("Delete \(deck.name)…", role: .destructive) { delete(deck) }
            } label: { MenuLabel("Decks", icon: "square.grid.3x3") }.pbMenu().accessibilityLabel("Choose a deck")
            Button { newDeck() } label: { Image(systemName: "plus") }.buttonStyle(.pb).accessibilityLabel("New deck")
            Spacer(minLength: 0)
            if layerName(deck) != "Personal" { Tag(layerName(deck)) }
        }
    }

    // MARK: Editor

    func editor(_ deck: Deck, compact: Bool) -> some View {
        let binding = Binding<Deck>(get: { draft ?? deck }, set: { draft = $0; dirty = true })
        return HStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if compact { listMenu(deck) }
                    HStack(spacing: 8) {
                        ThemedField("Deck name", text: binding.name, size: 22, weight: .semibold)
                        if !compact, layerName(deck) != "Personal" { Tag(layerName(deck)) }
                        Spacer(minLength: 0)
                        Button { undo() } label: { Image(systemName: "arrow.uturn.backward") }.buttonStyle(.pbQuiet)
                            .disabled(!history.canUndo).keyboardShortcut("z", modifiers: .command)
                            .help("Undo (Command-Z)").accessibilityLabel("Undo")
                        Button { redo() } label: { Image(systemName: "arrow.uturn.forward") }.buttonStyle(.pbQuiet)
                            .disabled(!history.canRedo).keyboardShortcut("z", modifiers: [.command, .shift])
                            .help("Redo (Shift-Command-Z)").accessibilityLabel("Redo")
                        if dirty {
                            Button("Revert") { select(model.library.deck(deck.id)); model.did("Back to the saved version", .undone) }.buttonStyle(.pb)
                            Button("Save") { save() }.buttonStyle(.pbPrimary)
                        }
                    }
                    chassis(binding)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                    // Keys keep their row and column on a Stream Deck; say which ones a smaller device leaves off.
                    ForEach(model.streamDecks, id: \.id) { device in
                        if let note = binding.wrappedValue.fitNote(deviceName: model.name(of: device), rows: device.model.rows, columns: device.model.columns) {
                            Label(note, systemImage: "rectangle.dashed").font(p.ui(12)).foregroundStyle(p.muted)
                        }
                    }
                    Muted("Drag a command onto a key, or one key onto another to swap them. Right-click a key to run, copy or duplicate it.", size: 12.5)
                        .multilineTextAlignment(.center).frame(maxWidth: .infinity)
                }
                .padding(.horizontal, 28).padding(.top, 14).padding(.bottom, 28)
            }
            VStack(spacing: 0) {
                ChoiceRow(options: Panel.allCases, selection: $panel, fills: true) { $0 == .key && selectedDial != nil ? "Dial" : $0.rawValue }
                    .padding(.horizontal, 16).padding(.top, 14).padding(.bottom, 4)
                Group {
                    switch panel {
                    case .deck: settings(binding)
                    case .commands: CommandDragList()
                    case .key:
                        if let pos = selectedPosition {
                            ButtonInspector(deck: binding, position: pos)
                        } else if let dial = selectedDial {
                            DialInspector(deck: binding, index: dial)
                        } else {
                            Muted("Select a key to change its label, look and command.", size: 13).padding(20)
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
            .frame(width: 304)
            .background(p.sidebar)
        }
        // A key or dial you pick opens beside the deck; with none, there are commands to drag.
        .onChange(of: selectedPosition) { _, pos in if pos != nil { panel = .key } else if selectedDial == nil, panel == .key { panel = .commands } }
        .onChange(of: selectedDial) { _, dial in if dial != nil { panel = .key } else if selectedPosition == nil, panel == .key { panel = .commands } }
    }

    func layerName(_ deck: Deck) -> String {
        guard let item = model.library.decks[deck.id] else { return "New deck" }
        return model.layerName(item.layer)
    }

    func settings(_ deck: Binding<Deck>) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                field("Size") {
                    Menu {
                        ForEach(Deck.presets.indices, id: \.self) { i in
                            let preset = Deck.presets[i]
                            Button("\(preset.name) (\(preset.rows)×\(preset.columns))") { resize(deck, preset.rows, preset.columns) }
                        }
                        Divider()
                        ForEach(["2x4", "3x3", "3x4", "4x4", "4x6", "5x8"], id: \.self) { size in
                            let rc = size.split(separator: "x").compactMap { Int($0) }
                            Button(size.replacingOccurrences(of: "x", with: "×")) { resize(deck, rc[0], rc[1]) }
                        }
                    } label: { MenuLabel("\(deck.wrappedValue.rows) rows × \(deck.wrappedValue.columns) columns") }.pbMenu()
                }
                field("Shows when this app is in front") {
                    AppField(value: Binding(get: { deck.wrappedValue.app ?? "" }, set: { deck.wrappedValue.app = $0.isEmpty ? nil : $0 }), placeholder: "Any app")
                    if deck.wrappedValue.app != nil, (deck.wrappedValue.window ?? "").isEmpty {
                        CheckRow("App's default deck", isOn: Binding(get: { deck.wrappedValue.isAppDefault == true }, set: { deck.wrappedValue.isAppDefault = $0 ? true : nil }))
                    }
                }
                if deck.wrappedValue.app != nil {
                    field("Only in windows named") {
                        PBTextField("Any window, or such as Mix: *", text: Binding(get: { deck.wrappedValue.window ?? "" }, set: { deck.wrappedValue.window = $0.isEmpty ? nil : $0 })).named("Window title this deck is for")
                    }
                }
                field("Opens from") {
                    PBPicker("Opens from", current: deck.wrappedValue.parentID.map { id in decks.first { $0.id == id }?.name ?? id } ?? "Top level", selection: deck.parentID) {
                        Text("Top level").tag(String?.none)
                        ForEach(decks.filter { $0.id != deck.wrappedValue.id && $0.parentID == nil }) { d in Text(d.name).tag(Optional(d.id)) }
                    }
                }
                field("Free keys") {
                    Button(deck.wrappedValue.list == nil ? "Fill from a list…" : "From \(deck.wrappedValue.list!.stateKey.isEmpty ? "a list" : deck.wrappedValue.list!.stateKey)…") { showList = true }
                        .buttonStyle(.pb)
                        .popover(isPresented: $showList) { DeckListEditor(deck: deck).environment(model).environment(\.palette, p) }
                    Muted("Make a key for each item of a list, such as your tracks or markers, each running the same command.", size: 12)
                }
                field("Phones and tablets") {
                    CheckRow("Show on phones", isOn: Binding(get: { deck.wrappedValue.showOnPhones != false }, set: { deck.wrappedValue.showOnPhones = $0 ? nil : false }))
                    Muted("Off keeps this deck, and the decks it opens, off phones and tablets. Stream Decks still show it.", size: 12)
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    func field<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) { FieldLabel(title); content() }
    }

    func resize(_ deck: Binding<Deck>, _ rows: Int, _ columns: Int) {
        var d = deck.wrappedValue
        let lost = d.buttons.filter { $0.position >= rows * columns }
        if !lost.isEmpty {
            let alert = NSAlert()
            alert.messageText = "Make the deck smaller?"
            alert.informativeText = "\(lost.count) button\(lost.count == 1 ? "" : "s") won't fit and will be removed: \(lost.map(\.label).joined(separator: ", "))."
            alert.addButton(withTitle: "Make smaller"); alert.addButton(withTitle: "Cancel")
            guard alert.runModal() == .alertFirstButtonReturn else { return }
        }
        // Keep each button's row and column where it still fits.
        let oldCols = d.columns
        d.buttons = d.buttons.compactMap { b in
            let r = b.position / oldCols, c = b.position % oldCols
            guard r < rows, c < columns else { return nil }
            var nb = b; nb.position = r * columns + c; return nb
        }
        d.rows = rows; d.columns = columns
        deck.wrappedValue = d
        if let s = selectedPosition, s >= rows * columns { selectedPosition = nil }
    }

    /// The deck as the thing on the desk: keys, and dials where it has them, set into one dark body.
    func chassis(_ deck: Binding<Deck>) -> some View {
        let hardware = model.hardwarePalette(p)
        return VStack(spacing: 22) {
            grid(deck.wrappedValue)
            dials(deck, hardware)
        }
        .environment(\.palette, hardware)
        .padding(22)
        .background(DeckBody(radius: p.bodyCorner, shadow: p.isDark ? 0.5 : 0.3).environment(\.palette, hardware))
        .frame(maxWidth: CGFloat(max(deck.wrappedValue.columns, 4)) * 122 + 44)
    }

    func grid(_ deck: Deck) -> some View {
        let state = model.engine.state
        // Free keys show what the list puts there now, dimmed, since they aren't the deck's own.
        let shown = deck.expanded(state: state)
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(minimum: 40, maximum: 112), spacing: 10), count: deck.columns), spacing: 10) {
            ForEach(0..<deck.capacity, id: \.self) { pos in
                let fromList = deck.list != nil && deck.button(at: pos) == nil && pos != deck.backPosition
                let base = fromList ? shown.button(at: pos) : deck.hardwareButton(at: pos)
                let now = base?.resolved(with: state)
                DeckKey(button: now, selected: selectedPosition == pos, lit: now?.color != nil && now?.color != base?.color, goesBack: pos == deck.backPosition,
                        commandName: deck.button(at: pos)?.commandID.flatMap { model.library.displayName($0) })
                    .opacity(fromList ? 0.6 : 1)
                    .help(fromList ? "From the list in \(deck.list?.stateKey ?? ""): put a key of your own here to replace it." : "")
                    .accessibilityValue("Row \(pos / deck.columns + 1), column \(pos % deck.columns + 1)\(now?.color == base?.color ? "" : ", lit")")
                    .onPress(radius: p.cardCorner) { selectedPosition = pos; selectedDial = nil }
                    .onDrag { NSItemProvider(object: "\(pos)" as NSString) }
                    .onDrop(of: [.text], isTargeted: nil) { providers in
                        providers.first?.loadObject(ofClass: NSString.self) { obj, _ in
                            guard let s = obj as? NSString else { return }
                            let text = s as String
                            DispatchQueue.main.async {
                                // A key dragged from the grid swaps; a command dragged from the list goes on the key.
                                if text.hasPrefix(Self.commandDragPrefix) { place(String(text.dropFirst(Self.commandDragPrefix.count)), at: pos) }
                                else if let from = Int(text) { swap(from, pos) }
                            }
                        }
                        return true
                    }
                    .contextMenu {
                        if let b = deck.button(at: pos) {
                            if let c = b.commandID { Button("Run now") { model.run(c, trigger: "Deck designer") } }
                            Button("Copy") { copyKey(b) }
                            Button("Duplicate") { duplicateKey(pos) }
                        }
                        if let copied = copiedKey { Button("Paste \"\(copied.label)\"") { paste(copied, at: pos) } }
                        if deck.button(at: pos) != nil { Divider(); Button("Clear") { clear(pos) } }
                    }
            }
        }
        .focusable()
        .focusEffectDisabled()
        // The keys work from the keyboard: arrows move the selection, whose ring shows where you are.
        .onMoveCommand { way in
            let at = selectedPosition ?? 0, column = at % deck.columns
            guard selectedPosition != nil else { selectedPosition = 0; selectedDial = nil; return }
            switch way {
            case .left where column > 0: selectedPosition = at - 1
            case .right where column < deck.columns - 1: selectedPosition = at + 1
            case .up where at >= deck.columns: selectedPosition = at - deck.columns
            case .down where at + deck.columns < deck.capacity: selectedPosition = at + deck.columns
            default: break
            }
        }
        .onCopyCommand { selectedPosition.flatMap { deck.button(at: $0) }.map { [itemProvider(for: $0)] } ?? [] }
        .onPasteCommand(of: [.text]) { providers in
            guard let pos = selectedPosition, let provider = providers.first else { return }
            _ = provider.loadObject(ofClass: NSString.self) { obj, _ in
                guard let text = obj as? NSString, let key = DeckEditing.decode(text as String) else { return }
                DispatchQueue.main.async { paste(key, at: pos) }
            }
        }
        .background {
            // Command-D duplicates the selected key; hidden, as the menu items above are the visible way in.
            Button("") { if let pos = selectedPosition { duplicateKey(pos) } }.keyboardShortcut("d", modifiers: .command).opacity(0)
                .accessibilityHidden(true)
        }
    }

    // MARK: Dials

    /// Stream Deck + knobs. Shown on 2×4 decks, or any deck that already has dials. More than four make pages,
    /// turned by swiping the touch strip.
    @ViewBuilder func dials(_ deck: Binding<Deck>, _ p: Palette) -> some View {
        let d = deck.wrappedValue
        if d.dials != nil || (d.rows == 2 && d.columns == 4) {
            let pages = d.dialPageCount(dialCount: 4)
            let page = min(dialPage, pages)
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    FieldLabel("Dials").help("Stream Deck +: turn left, turn right, press, hold, or tap the strip above.")
                    Spacer()
                    if pages > 1 || page > 0 {
                        Button { dialPage = max(0, page - 1); selectedDial = nil } label: { Image(systemName: "chevron.left") }
                            .buttonStyle(.pbSmall).disabled(page == 0).help("Previous page of dials").accessibilityLabel("Previous page of dials")
                        Text("Page \(page + 1) of \(max(pages, page + 1))").font(p.mono(12)).foregroundStyle(p.muted)
                        Button { dialPage = page + 1; selectedDial = nil } label: { Image(systemName: "chevron.right") }
                            .buttonStyle(.pbSmall).disabled(page + 1 >= pages).help("Next page of dials").accessibilityLabel("Next page of dials")
                    }
                    Button("Add a page") { dialPage = pages; selectedDial = pages * 4 }
                        .buttonStyle(.pbSmall).disabled(page >= pages || d.dials == nil)
                        .help("Four more dials. On the Stream Deck +, swipe the strip to reach them.")
                }
                HStack(spacing: 10) {
                    ForEach(0..<4, id: \.self) { slot in
                        let i = page * 4 + slot
                        let dial = d.dial(i)
                        let on = selectedDial == i
                        VStack(spacing: 10) {
                            // The touch strip above each dial names it.
                            Text(dial?.label.isEmpty == false ? dial!.label : "Dial \(slot + 1)")
                                .font(p.label(13)).foregroundStyle(dial == nil ? p.muted : p.text).lineLimit(1).minimumScaleFactor(0.8)
                                .padding(.horizontal, 6).frame(maxWidth: .infinity, minHeight: 30)
                                .background(p.background, in: RoundedRectangle(cornerRadius: p.smallCorner))
                            Knob(on: on)
                            Text((dial?.setCount ?? 0) == 0 ? "Not set" : "\(dial!.setCount) of 5 set")
                                .font(p.ui(12)).foregroundStyle(p.muted)
                        }
                        .frame(maxWidth: 112)
                        .contentShape(Rectangle())
                        .accessibilityElement(children: .combine)
                        .accessibilityAddTraits(on ? .isSelected : [])
                        .onPress(radius: p.cardCorner) { selectedDial = i; selectedPosition = nil }
                    }
                }
                .frame(maxWidth: .infinity)
                if pages > 1 {
                    Muted("Swipe the touch strip right to left for the next page, left to right for the one before. Dots on the strip show which page is up.", size: 12)
                }
            }
        }
    }

    // MARK: Actions

    func select(_ d: Deck?) {
        restored = d
        draft = d; dirty = false; selectedPosition = nil; selectedDial = nil; dialPage = 0
        if panel == .key { panel = .commands }
        history.reset()
        model.selectedDeckID = d?.id
    }

    func confirmLeave(_ then: () -> Void) {
        if dirty {
            let alert = NSAlert()
            alert.messageText = "Save changes to \(draft?.name ?? "this deck")?"
            alert.addButton(withTitle: "Save"); alert.addButton(withTitle: "Don't save"); alert.addButton(withTitle: "Cancel")
            switch alert.runModal() {
            case .alertFirstButtonReturn: save()
            case .alertSecondButtonReturn: break
            default: return
            }
        }
        then()
    }

    func save() {
        guard let d = draft else { return }
        let layer = model.library.decks[d.id]?.layer ?? .personal
        if case .pack = layer { model.save(d, layer: .personal) } else { model.save(d, layer: layer) }
        dirty = false
    }

    func newDeck() {
        confirmLeave {
            let d = Deck(name: "New deck", rows: 3, columns: 5)
            model.save(d, saying: "Made a new deck", .added)
            select(d)
        }
    }

    func duplicate(_ d: Deck) {
        var c = d
        c.id = IDGenerator.make(); c.name = d.name + " copy"
        c.buttons = c.buttons.map { var b = $0; b.id = IDGenerator.make(); return b }
        model.save(c, saying: "Made \(c.name)", .added); select(c)
    }

    func delete(_ d: Deck) {
        let alert = NSAlert()
        alert.messageText = "Delete \(d.name)?"
        alert.informativeText = "Sub-decks that open from it stay in the library."
        alert.addButton(withTitle: "Delete"); alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        do { try model.library.deleteDeck(d.id); model.reload(); if draft?.id == d.id { select(decks.first) }; model.did("Deleted \(d.name)", .removed) }
        catch { model.toast = "Couldn't delete: \(error.localizedDescription)" }
    }

    func swap(_ a: Int, _ b: Int) {
        guard var d = draft, a != b else { return }
        let ba = d.button(at: a), bb = d.button(at: b)
        d.buttons.removeAll { $0.position == a || $0.position == b }
        if var x = ba { x.position = b; d.buttons.append(x) }
        if var y = bb { y.position = a; d.buttons.append(y) }
        d.buttons.sort { $0.position < $1.position }
        draft = d; dirty = true; selectedPosition = b
        model.did(bb == nil ? "Moved to key \(b + 1)" : "Swapped keys \(a + 1) and \(b + 1)")
    }

    static let commandDragPrefix = "sonicflow-command:"

    func place(_ commandID: String, at pos: Int) {
        guard var d = draft else { return }
        let name = model.library.displayName(commandID) ?? commandID
        d.assign(commandID: commandID, label: name, at: pos)
        draft = d; dirty = true; selectedPosition = pos
        model.did("Put \(name) on key \(pos + 1)", .added)
    }

    // MARK: Copy, paste, duplicate, undo

    /// A key on the pasteboard: its own type, and the same JSON as text.
    func itemProvider(for b: DeckButton) -> NSItemProvider {
        NSItemProvider(object: DeckEditing.encode(b) as NSString)
    }

    var copiedKey: DeckButton? {
        NSPasteboard.general.string(forType: NSPasteboard.PasteboardType(DeckEditing.pasteboardType)).flatMap(DeckEditing.decode)
            ?? NSPasteboard.general.string(forType: .string).flatMap(DeckEditing.decode)
    }

    func copyKey(_ b: DeckButton) {
        model.copy(DeckEditing.encode(b), saying: "Copied \(b.label.isEmpty ? "the key" : b.label)",
                   type: NSPasteboard.PasteboardType(DeckEditing.pasteboardType))
    }

    func paste(_ b: DeckButton, at pos: Int) {
        guard let d = draft else { return }
        draft = DeckEditing.paste(b, at: pos, into: d); dirty = true; selectedPosition = pos
        model.did("Pasted on key \(pos + 1)", .added)
    }

    func duplicateKey(_ pos: Int) {
        guard let d = draft else { return }
        guard let (copy, to) = DeckEditing.duplicate(at: pos, in: d) else { model.toast = "There's no free key to duplicate it to."; return }
        draft = copy; dirty = true; selectedPosition = to
        model.did("Duplicated to key \(to + 1)", .added)
    }

    func undo() {
        guard let d = draft, let before = history.undo(current: d) else { return }
        restored = before; draft = before; dirty = true
        model.did("Undone", .undone)
    }

    func redo() {
        guard let d = draft, let after = history.redo(current: d) else { return }
        restored = after; draft = after; dirty = true
        model.did("Done again", .undone)
    }

    func clear(_ pos: Int) {
        guard var d = draft else { return }
        d.buttons.removeAll { $0.position == pos }
        draft = d; dirty = true
        model.did("Cleared key \(pos + 1)", .removed)
    }
}

/// Commands to drag onto keys, shown beside the grid when no key is selected.
struct CommandDragList: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p
    /// Room at the sides; none where the panel has its own.
    var inset: CGFloat
    @State private var query = ""
    init(inset: CGFloat = 16) { self.inset = inset }

    var commands: [Command] {
        let all = model.library.sortedCommands
        guard !query.isEmpty else { return all }
        return all.filter { $0.name.localizedCaseInsensitiveContains(query) || $0.tags.contains { $0.localizedCaseInsensitiveContains(query) } }
    }

    var body: some View {
        let symbols = model.commandSymbols
        VStack(alignment: .leading, spacing: 10) {
            PBTextField("Search commands", text: $query, icon: "magnifyingglass")
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 1) {
                    ForEach(commands, id: \.id) { c in
                        Hover { h in
                            HStack(spacing: 10) {
                                IconTile(symbol: AppModel.symbol(for: c, in: symbols), size: 24)
                                Text(c.name).font(p.ui(13)).foregroundStyle(p.text).lineLimit(2)
                                Spacer(minLength: 0)
                                Image(systemName: "line.3.horizontal").font(.system(size: 10)).foregroundStyle(h ? p.muted : .clear).accessibilityHidden(true)
                            }
                            .padding(.vertical, 5).padding(.horizontal, 8)
                            .background(h ? p.raised : .clear, in: RoundedRectangle(cornerRadius: p.radius))
                            .contentShape(Rectangle())
                        }
                        .onDrag { NSItemProvider(object: (DecksScreen.commandDragPrefix + c.id) as NSString) }
                        .accessibilityHint("Drag onto a deck button")
                    }
                }.padding(.bottom, 12)
            }.fadedFoot()
        }
        .padding(.horizontal, inset).padding(.top, 10)
        .frame(maxHeight: .infinity, alignment: .top)
    }
}

/// A deck's layout in miniature, in its keys' own colors.
struct DeckThumbnail: View {
    @Environment(\.palette) var p
    let deck: Deck

    var body: some View {
        let gap: CGFloat = 1.5
        let side = min((34 - gap * CGFloat(deck.columns - 1)) / CGFloat(max(deck.columns, 1)), (22 - gap * CGFloat(deck.rows - 1)) / CGFloat(max(deck.rows, 1)))
        VStack(spacing: gap) {
            ForEach(0..<max(deck.rows, 1), id: \.self) { row in
                HStack(spacing: gap) {
                    ForEach(0..<max(deck.columns, 1), id: \.self) { column in
                        let b = deck.button(at: row * deck.columns + column)
                        RoundedRectangle(cornerRadius: 1).fill(b == nil ? p.border : b?.color.map { Color(hex: $0) } ?? b?.icon.map { Color(hex: SymbolHue.of($0).top) } ?? p.muted)
                            .frame(width: max(side, 1.5), height: max(side, 1.5))
                    }
                }
            }
        }
        .frame(width: 42, height: 30)
        .background(p.well, in: RoundedRectangle(cornerRadius: p.smallCorner))
        .overlay(RoundedRectangle(cornerRadius: p.smallCorner).strokeBorder(p.hairline))
        .accessibilityHidden(true)
    }
}

/// The dark body a deck's keys sit in, lit along its top edge.
struct DeckBody: View {
    @Environment(\.palette) var p
    var radius: CGFloat = 26
    var shadow = 0.5
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius)
        shape.fill(p.flat ? AnyShapeStyle(p.well) : AnyShapeStyle(LinearGradient(colors: [p.surface, p.well, p.well], startPoint: .top, endPoint: .bottom)))
            .overlay(shape.strokeBorder(LinearGradient(colors: [.white.opacity(p.flat ? 0 : 0.18), .white.opacity(p.flat ? 0 : 0.04)], startPoint: .top, endPoint: .center)))
            .overlay(shape.strokeBorder(p.hairline))
            .compositingGroup()
            // No wider than the room beside the deck, whose scroll view would cut it off in a line.
            .shadow(color: .black.opacity(shadow), radius: 14, y: 12)
    }
}

/// A key's face. With no color of its own it's lit from within by its icon's; an empty one is a hole in the body.
struct KeyCapFill: View {
    @Environment(\.palette) var p
    let color: Color?
    let icon: String?
    var empty = false
    var radius: CGFloat = 12
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius)
        if p.flat || !p.isDark {
            shape.fill(color ?? (empty ? p.background.opacity(0.6) : p.isDark ? p.raised : p.surface))
        } else if empty {
            shape.fill(p.well.shadow(.inner(color: .black.opacity(0.6), radius: 4, y: 2)))
                .overlay(shape.strokeBorder(LinearGradient(colors: [.clear, .white.opacity(0.07)], startPoint: .center, endPoint: .bottom)))
        } else {
            shape.fill(LinearGradient(colors: [p.raisedTop, p.surface], startPoint: .top, endPoint: .bottom))
                .overlay {
                    if let color {
                        shape.fill(color)
                        shape.fill(LinearGradient(colors: [.white.opacity(0.14), .clear], startPoint: .top, endPoint: .bottom))
                    } else if let icon, icon.hasPrefix("sf:") {
                        let glow = Color(hex: SymbolHue.of(icon).top)
                        shape.fill(EllipticalGradient(colors: [glow.opacity(0.32), glow.opacity(0)], center: UnitPoint(x: 0.5, y: 0.28), startRadiusFraction: 0, endRadiusFraction: 0.75))
                    }
                }
                .overlay(shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.18), .clear], startPoint: .top, endPoint: .center)))
                .compositingGroup()
                .shadow(color: .black.opacity(0.5), radius: 2, y: 2)
        }
    }
}

/// A dial seen from above, its pointer at twelve o'clock.
struct Knob: View {
    @Environment(\.palette) var p
    var on = false
    var body: some View {
        Circle().fill(LinearGradient(colors: [p.raisedTop, p.surface], startPoint: .top, endPoint: .bottom))
            .overlay(Circle().strokeBorder(LinearGradient(colors: [p.rim, .clear], startPoint: .top, endPoint: .center)))
            .overlay(Circle().strokeBorder(on ? p.accent : p.hairline, lineWidth: on ? 2 : 1))
            .overlay(alignment: .top) { Capsule().fill(on ? p.accent : p.muted).frame(width: 3, height: 11).padding(.top, 6) }
            .frame(width: 50, height: 50)
            .shadow(color: .black.opacity(p.isDark ? 0.4 : 0.15), radius: 5, y: 3)
    }
}

/// One key as it looks on hardware and phones.
struct DeckKey: View {
    @Environment(\.palette) var p
    @Environment(AppModel.self) private var model: AppModel?
    let button: DeckButton?
    var selected = false
    /// A state rule has it lit right now: it glows in its color.
    var lit = false
    /// A folder's Back key, which needs no command.
    var goesBack = false
    var commandName: String?

    var body: some View {
        let bg = button?.color.map { Color(hex: $0) } ?? (button == nil ? p.background.opacity(0.6) : p.isDark ? p.raised : p.surface)
        let fg = button?.ink.map { Color(hex: $0) } ?? p.text
        // Square whatever is on it, or nothing: what's on the key is laid over the square and has no say in its size.
        Color.clear.aspectRatio(1, contentMode: .fit).overlay {
            GeometryReader { g in
                // Icon and label shrink with the key, so labels on a small deck still wrap to two lines of one size.
                let side = g.size.width, small = min(1, side / 88)
                let label = button?.label ?? ""
                VStack(spacing: 2) {
                    if let icon = button?.icon {
                        KeyIcon(name: icon, base: model?.library.root, tile: button?.color == nil, size: 30 * small).foregroundStyle(fg)
                            .padding(.top, label.isEmpty ? 0 : side * 0.04)
                    }
                    // The label sits in the middle of what's left, so icons line up across keys however long the labels are.
                    if !label.isEmpty {
                        Text(label).font(p.label(13 * small)).foregroundStyle(fg).multilineTextAlignment(.center).lineLimit(3)
                            .minimumScaleFactor(0.65).frame(maxHeight: .infinity)
                    }
                    if button != nil, !goesBack, button?.commandID == nil, button?.subDeckID == nil {
                        Text("No command").font(p.label(11)).foregroundStyle(p.error).lineLimit(1).minimumScaleFactor(0.7)
                    }
                }
                .padding(5)
                .frame(width: side, height: g.size.height)
            }
        }
        .background(KeyCapFill(color: button?.color.map { Color(hex: $0) }, icon: button?.icon, empty: button == nil))
        .overlay(RoundedRectangle(cornerRadius: p.cardCorner).strokeBorder(p.hairline))
        // It opens a deck: in the corner, where the label keeps its room.
        .overlay(alignment: .topTrailing) {
            if button?.subDeckID != nil { Image(systemName: "chevron.right.2").font(.system(size: 9, weight: .semibold)).foregroundStyle(fg.opacity(0.7)).padding(7) }
        }
        .shadow(color: lit ? bg.opacity(0.55) : .clear, radius: lit ? 10 : 0)
        // Outside the key, so it shows on a key of any color.
        .overlay(RoundedRectangle(cornerRadius: p.cardCorner).strokeBorder(selected ? p.accent : .clear, lineWidth: 2).padding(-4))
        .animation(.fade, value: selected)
        .contentShape(Rectangle())
        .help(commandName ?? "")
        .accessibilityElement(children: .combine)
        .accessibilityLabel(button.map { $0.label.isEmpty ? commandName ?? "Key without a label" : $0.label } ?? "Empty key")
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }
}

/// A key's icon. A symbol on a key without a color of its own sits on a tile in the symbol's color, as it does on the
/// Stream Deck and on phones; on a colored key it takes the key's text color.
struct KeyIcon: View {
    let name: String
    var base: URL?
    var tile = true
    var size: CGFloat = 30
    var body: some View {
        if tile, name.hasPrefix("sf:") { IconTile(symbol: String(name.dropFirst(3)), size: size) } else { DeckIcon(name: name, base: base, size: size * 0.8) }
    }
}

/// Icons: "sf:mic" is an SF Symbol, a short string is an emoji, anything else is a file in the library.
struct DeckIcon: View {
    let name: String
    /// The library folder, for icons stored inside it.
    var base: URL? = nil
    /// Points across: keys use 24; surface images pass their own size.
    var size: CGFloat = 24
    var body: some View {
        if name.hasPrefix("sf:") {
            Image(systemName: SFSymbols.drawn(String(name.dropFirst(3)))).font(.system(size: size * 0.75))
        } else if name.count <= 2 {
            Text(name).font(.system(size: size * 0.83))
        } else if let img = NSImage(contentsOfFile: name.hasPrefix("/") ? name : base.map { $0.appendingPathComponent(name).path } ?? name) {
            Image(nsImage: img).resizable().scaledToFit().frame(width: size, height: size)
        }
    }
}

struct ButtonInspector: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p
    @Binding var deck: Deck
    let position: Int

    var button: Binding<DeckButton> {
        Binding(get: { deck.button(at: position) ?? DeckButton(position: position, label: "") },
                set: { b in
                    if b.label.isEmpty && b.commandID == nil && b.subDeckID == nil && b.icon == nil && b.color == nil {
                        deck.buttons.removeAll { $0.position == position }
                    } else { deck.set(b) }
                })
    }

    enum Action: String, CaseIterable { case command = "Command", subDeck = "Sub-deck" }

    var body: some View {
        let b = button
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                GroupLabel("Key \(position + 1)")
                FieldLabel("Label")
                PBTextField("Label", text: b.label).named("Label")
                FieldLabel("Does")
                ChoiceRow(options: Action.allCases, selection: Binding(
                    get: { b.wrappedValue.subDeckID != nil ? .subDeck : .command },
                    set: { a in
                        if a == .subDeck { b.wrappedValue.commandID = nil; if b.wrappedValue.subDeckID == nil { b.wrappedValue.subDeckID = "" } }
                        else { b.wrappedValue.subDeckID = nil }
                    })) { $0.rawValue }
                if b.wrappedValue.subDeckID != nil {
                    Picker("", selection: Binding(get: { b.wrappedValue.subDeckID ?? "" }, set: { b.wrappedValue.subDeckID = $0 })) {
                        Text("Choose a deck").tag("")
                        ForEach(model.library.sortedDecks.filter { $0.id != deck.id }) { d in Text(d.name).tag(d.id) }
                    }.labelsHidden()
                    Button("New sub-deck") { newSubDeck(b) }.buttonStyle(.pbSmall)
                } else {
                    CommandPicker(commandID: b.commandID) { title in
                        if b.wrappedValue.label.isEmpty, let title { b.wrappedValue.label = title }
                    }
                }
                FieldLabel("Icon")
                IconField(icon: b.icon)
                HStack {
                    colorPicker("Color", Binding(get: { b.wrappedValue.color }, set: { b.wrappedValue.color = $0 }))
                    colorPicker("Text", Binding(get: { b.wrappedValue.textColor }, set: { b.wrappedValue.textColor = $0 }))
                }
                StateRulesEditor(rules: b.stateRules, commandID: b.wrappedValue.commandID)
                if deck.button(at: position) != nil {
                    Button("Clear key", role: .destructive) { deck.buttons.removeAll { $0.position == position }; model.did("Cleared key \(position + 1)", .removed) }.buttonStyle(.pbSmall)
                }
            }
            .padding(20)
        }
    }

    func colorPicker(_ title: String, _ hex: Binding<String?>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            FieldLabel(title)
            HStack(spacing: 6) {
                ColorDot("Choose a color", color: Binding(get: { hex.wrappedValue.map { Color(hex: $0) } ?? p.surface },
                                                   set: { hex.wrappedValue = $0.hexString }), size: 22)
                if hex.wrappedValue != nil { Button("Reset") { hex.wrappedValue = nil }.buttonStyle(.pbPlain).font(p.ui(12)).foregroundStyle(p.accent) }
            }
        }
    }

    func newSubDeck(_ b: Binding<DeckButton>) {
        let sub = Deck(name: b.wrappedValue.label.isEmpty ? "\(deck.name) more" : b.wrappedValue.label, rows: deck.rows, columns: deck.columns,
                       app: deck.app, parentID: deck.id)
        model.save(sub, saying: "Made \(sub.name)", .added)
        b.wrappedValue.subDeckID = sub.id
        if b.wrappedValue.label.isEmpty { b.wrappedValue.label = sub.name }
    }
}

/// Searchable command menu.
struct CommandPicker: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p
    /// A command ID, or `commandID#preset`.
    @Binding var commandID: String?
    /// Called with a short title for what was picked: the command's name, or the preset's.
    var onPick: (String?) -> Void = { _ in }
    @State private var query = ""
    @State private var open = false

    struct Choice: Identifiable { var id: String; var title: String; var detail: String; var isPreset: Bool; var short: String }

    var body: some View {
        let resolves = commandID.map(model.library.resolves) ?? false
        Button { open = true } label: {
            HStack {
                Text(commandID.flatMap { model.library.displayName($0) } ?? (commandID == nil ? "Choose a command" : "Missing: \(commandID!)"))
                    .foregroundStyle(resolves ? p.text : (commandID == nil ? p.muted : p.error))
                Spacer()
                Image(systemName: "chevron.up.chevron.down").font(.system(size: 10)).foregroundStyle(p.muted)
            }
            .font(p.ui(14)).padding(.horizontal, 12).frame(minHeight: 40)
            .background(p.background, in: RoundedRectangle(cornerRadius: p.radius))
            .overlay(RoundedRectangle(cornerRadius: p.radius).strokeBorder(p.border))
        }
        .buttonStyle(.pbPlain)
        .popover(isPresented: $open) {
            VStack(alignment: .leading, spacing: 8) {
                PBTextField("Search commands and presets", text: $query)
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(results) { c in
                            Button { commandID = c.id; onPick(c.short); open = false } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(c.title).font(p.ui(14)).foregroundStyle(p.text)
                                    Text(c.detail).font(p.ui(12)).foregroundStyle(p.muted)
                                }
                                .padding(.leading, c.isPreset ? 16 : 0)
                                .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 6).contentShape(Rectangle())
                            }.buttonStyle(.pbPlain)
                        }
                    }
                }.frame(height: 300)
                if commandID != nil { Button("No command") { commandID = nil; onPick(nil); open = false }.buttonStyle(.pbSmall) }
            }
            .padding(12).frame(width: 340).background(p.background)
        }
    }

    func choices(_ c: Command) -> [Choice] {
        let detail = [c.app.map(AppNames.display), c.tags.first].compactMap { $0 }.joined(separator: " · ")
        return [Choice(id: c.id, title: c.name, detail: detail, isPreset: false, short: c.name)]
            + c.presets.map { pr in Choice(id: CommandRef(commandID: c.id, presetKey: pr.key).string, title: pr.name, detail: "Preset", isPreset: true, short: pr.name) }
    }

    var results: [Choice] {
        if query.isEmpty { return model.library.sortedCommands.flatMap(choices) }
        return model.library.search(query).compactMap { hit -> Choice? in
            switch hit.kind {
            case .command:
                guard let c = model.library.command(hit.id) else { return nil }
                return choices(c)[0]
            case .preset:
                return Choice(id: hit.id, title: hit.title, detail: hit.subtitle, isPreset: false, short: CommandRef(hit.id).presetKey.flatMap { model.library.command(hit.id)?.preset($0)?.name } ?? hit.title)
            default: return nil
            }
        }
    }
}

/// Edits one Stream Deck + dial: its touch strip label and a command for each way it moves.
struct DialInspector: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p
    @Binding var deck: Deck
    let index: Int

    var dial: Binding<DeckDial> {
        Binding(get: { deck.dial(index) ?? DeckDial(index: index) },
                set: { d in
                    if d.isEmpty { deck.dials?.removeAll { $0.index == index }; if deck.dials?.isEmpty == true { deck.dials = nil } }
                    else { deck.set(d) }
                })
    }

    func ref(_ key: WritableKeyPath<DeckDial, String?>) -> Binding<String?> {
        Binding(get: { dial.wrappedValue[keyPath: key] }, set: { var d = dial.wrappedValue; d[keyPath: key] = $0; dial.wrappedValue = d })
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                GroupLabel(index >= 4 ? "Dial \(index % 4 + 1), page \(index / 4 + 1)" : "Dial \(index + 1)")
                FieldLabel("Label on the strip")
                PBTextField("Vocal level", text: Binding(get: { dial.wrappedValue.label }, set: { var d = dial.wrappedValue; d.label = $0; dial.wrappedValue = d })).named("Label on the strip")
                FieldLabel("Turn left")
                CommandPicker(commandID: ref(\.left)) { title in if dial.wrappedValue.label.isEmpty, let title { var d = dial.wrappedValue; d.label = title; dial.wrappedValue = d } }
                FieldLabel("Turn right")
                CommandPicker(commandID: ref(\.right))
                FieldLabel("Press")
                CommandPicker(commandID: ref(\.press))
                FieldLabel("Press and hold")
                CommandPicker(commandID: ref(\.hold))
                FieldLabel("Tap the strip")
                CommandPicker(commandID: ref(\.touch))
                Muted("Turning passes {{dialSteps}}, how many clicks the knob moved, and {{dialDelta}}, negative to the left. Use them with Repeat to move a fader by the right amount. Tapping the strip runs Press when it has no command of its own. With a hold command, holding the dial or the strip above it for half a second runs it, and Press runs when a short press comes back up.", size: 12)
                if deck.dial(index) != nil {
                    Button("Clear dial", role: .destructive) { deck.dials?.removeAll { $0.index == index }; if deck.dials?.isEmpty == true { deck.dials = nil }; model.did("Cleared dial \(index + 1)", .removed) }.buttonStyle(.pbSmall)
                }
            }
            .padding(20)
        }
    }
}

/// "Red while record is armed": state key, value, and the look to use.
struct StateRulesEditor: View {
    @Environment(\.palette) var p
    @Environment(AppModel.self) private var model: AppModel?
    @Binding var rules: [StateRule]
    /// The key's command, so "while it runs" can be offered.
    var commandID: String? = nil
    @State private var asRules = false

    /// Keys the installed packs keep up to date from the app's menus, such as protools.loop.
    /// App state a key can show: ticked menu items, and labelled OSC replies whose key names one thing.
    var watched: [(key: String, display: String)] {
        let menus = (model?.workspace.stateWatcher.current ?? []).map { (key: $0.key, display: $0.display) }
        let osc = (model?.workspace.oscFeedback ?? []).flatMap(\.rules)
            .filter { !$0.key.contains("$") }
            .map { (key: $0.key, display: $0.label ?? $0.key) }
        var seen = Set<String>()
        return (menus + osc).filter { seen.insert($0.key).inserted }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                FieldLabel("State rules")
                Spacer()
                if !sources.isEmpty {
                    Menu {
                        ForEach(sources, id: \.key) { w in Button(w.display) { showOnOff(w.key) } }
                    } label: { MenuLabel("On/off from") }
                    .pbMenu(PBButtonStyle(compact: true))
                    .help("Lights the key while that's on, such as Loop playback, with the two looks written for you.")
                }
                Button("Add rule") { rules.append(StateRule(key: "protools.recordArmed", equals: true, color: "#FF5A4F")); asRules = true }.buttonStyle(.pbSmall)
            }
            if rules.isEmpty { Muted("Change the look while something is true, like red while record is armed.", size: 12) }
            if !asRules, let pair = StateRule.OnOff(rules: rules) {
                onOffEditor(pair)
            } else {
                ruleRows
            }
            Muted("Running commands set command.<id>.running. Packs keep app state such as protools.loop up to date while the app is in front. Scripts set any key with state.set(key, value).", size: 11)
        }
    }

    /// What a key can show on or off: app state the packs keep, and the key's own command while it runs.
    var sources: [(key: String, display: String)] {
        var out = watched
        if let id = commandID.map({ CommandRef($0).commandID }) {
            out.insert((key: "command.\(id).running", display: "While this key's command runs"), at: 0)
        }
        return out
    }

    func showOnOff(_ key: String) {
        // An on/off key replaces an earlier on/off pair; other rules are kept, after it.
        let kept = StateRule.OnOff(rules: rules) == nil ? rules : []
        rules = StateRule.OnOff.standard(key).rules + kept
        asRules = !kept.isEmpty
    }

    /// The on and off looks side by side, for a key that's one on/off pair.
    @ViewBuilder func onOffEditor(_ pair: StateRule.OnOff) -> some View {
        let name = sources.first { $0.key == pair.key }?.display ?? pair.key
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("On or off from").font(p.ui(12)).foregroundStyle(p.muted)
                Text(name).font(p.ui(12, .semibold)).foregroundStyle(p.text)
                if let state = model?.engine.state { Tag(pair.on.matches(state) ? "On now" : "Off now", pair.on.matches(state) ? .ok : .plain) }
                Spacer()
                Button("Edit as rules") { asRules = true }.buttonStyle(.pbPlain).font(p.ui(12)).foregroundStyle(p.accent)
            }
            lookRow("On", rule: Binding(get: { pair.on }, set: { var o = pair; o.on = $0; rules = o.rules }))
            lookRow("Off", rule: Binding(get: { pair.off ?? StateRule(key: pair.key, equals: false) }, set: { var o = pair; o.off = $0; rules = o.rules }))
        }
        .padding(8).background(p.surface, in: RoundedRectangle(cornerRadius: p.radius))
    }

    func lookRow(_ title: String, rule: Binding<StateRule>) -> some View {
        HStack {
            Text(title).font(p.ui(12)).foregroundStyle(p.muted).frame(width: 28, alignment: .leading)
            ColorDot("Choose a color", color: Binding(get: { rule.wrappedValue.color.map { Color(hex: $0) } ?? p.surface },
                                               set: { rule.wrappedValue.color = $0.hexString }), size: 22)
                .accessibilityLabel("\(title) color")
            TextField(title == "On" ? "label while on" : "label while off (the key's own)",
                      text: Binding(get: { rule.wrappedValue.label ?? "" }, set: { rule.wrappedValue.label = $0.isEmpty ? nil : $0 }))
                .textFieldStyle(.roundedBorder)
            TextField("icon", text: Binding(get: { rule.wrappedValue.icon ?? "" }, set: { rule.wrappedValue.icon = $0.isEmpty ? nil : $0 }))
                .textFieldStyle(.roundedBorder).font(p.mono(12)).frame(width: 110)
        }
    }

    @ViewBuilder var ruleRows: some View {
            ForEach(rules.indices, id: \.self) { i in
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("When").font(p.ui(12)).foregroundStyle(p.muted)
                        TextField("state key", text: $rules[i].key).textFieldStyle(.roundedBorder).font(p.mono(12))
                        Text("is").font(p.ui(12)).foregroundStyle(p.muted)
                        TextField("true", text: Binding(get: { rules[i].equals.description }, set: { rules[i].equals = JSONValue.parseLoose($0) }))
                            .textFieldStyle(.roundedBorder).font(p.mono(12)).frame(width: 60)
                        if let state = model?.engine.state, rules[i].matches(state) { Tag("Now true", .ok) }
                    }
                    HStack {
                        Text("use").font(p.ui(12)).foregroundStyle(p.muted)
                        ColorDot("Choose a color", color: Binding(get: { rules[i].color.map { Color(hex: $0) } ?? p.surface }, set: { rules[i].color = $0.hexString }), size: 22)
                        TextField("label", text: Binding(get: { rules[i].label ?? "" }, set: { rules[i].label = $0.isEmpty ? nil : $0 })).textFieldStyle(.roundedBorder)
                        Button { rules.remove(at: i) } label: { Image(systemName: "trash") }.buttonStyle(.pbPlain).foregroundStyle(p.muted).accessibilityLabel("Remove rule")
                    }
                }
                .padding(8).background(p.surface, in: RoundedRectangle(cornerRadius: p.radius))
            }
    }
}

extension Color {
    var hexString: String {
        let ns = NSColor(self).usingColorSpace(.sRGB) ?? .black
        return String(format: "#%02X%02X%02X", Int(round(ns.redComponent * 255)), Int(round(ns.greenComponent * 255)), Int(round(ns.blueComponent * 255)))
    }
}

extension JSONValue {
    /// "true", "3" and "\"text\"" become the matching values; anything else is a string.
    static func parseLoose(_ s: String) -> JSONValue {
        let t = s.trimmingCharacters(in: .whitespaces)
        if t == "true" { return .bool(true) }
        if t == "false" { return .bool(false) }
        if t == "null" || t.isEmpty { return .null }
        if let d = Double(t) { return .number(d) }
        if t.hasPrefix("\""), t.hasSuffix("\""), t.count >= 2 { return .string(String(t.dropFirst().dropLast())) }
        return .string(t)
    }
}

/// Sets a deck's free keys to come from a list in live state: a key per item, each running one command with the
/// item as its inputs, and More when the list is longer than the free keys.
struct DeckListEditor: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p
    @Binding var deck: Deck

    var list: Binding<DeckList> {
        Binding(get: { deck.list ?? DeckList(stateKey: "", commandID: "") }, set: { deck.list = $0 })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Keys from a list").font(p.ui(15, .semibold)).foregroundStyle(p.text)
            Muted("Each free key shows one item of a list that a script, a State set step or an app's OSC replies keep in live state, such as track or marker names. Pressing it runs the command below with that item. Your own keys stay where they are.", size: 12)
            CheckRow("Fill free keys from a list", isOn: Binding(get: { deck.list != nil }, set: { on in
                deck.list = on ? (deck.list ?? DeckList(stateKey: "", commandID: "")) : nil
            }))
            if deck.list != nil {
                FieldLabel("List in state key")
                PBTextField("such as live.trackNames", text: list.stateKey, mono: true).named("List in state key")
                Muted("A list of names, or of objects with a title or name: state.set(\"markers\", [\"Verse\", \"Chorus\"]).", size: 12)
                FieldLabel("Each key runs")
                CommandPicker(commandID: Binding(get: { list.wrappedValue.commandID.isEmpty ? nil : list.wrappedValue.commandID },
                                                 set: { list.wrappedValue.commandID = $0 ?? "" }))
                let inputs = model.library.command(String(list.wrappedValue.commandID.split(separator: "#").first ?? ""))?.inputs.map(\.key) ?? []
                if !inputs.isEmpty {
                    HStack(spacing: 12) {
                        inputPicker("The item's name goes to", template: "{{itemTitle}}", inputs: inputs)
                        inputPicker("Its place, from 1, goes to", template: "{{itemIndex}}", inputs: inputs)
                    }
                }
                Muted("The command also gets {{item}}, {{itemTitle}}, {{itemIndex}} (its place in the list, from 1), {{itemIndex0}} (from 0) and an object's own fields.", size: 12)
                FieldLabel("Light the key named by state key")
                HStack(spacing: 8) {
                    PBTextField("Optional, such as live.selectedTrack", text: Binding(get: { list.wrappedValue.selectedKey ?? "" },
                                                                                set: { list.wrappedValue.selectedKey = $0.isEmpty ? nil : $0 }), mono: true).named("Light the key named by state key")
                    ListLitPicker(selectedValue: list.selectedValue, fields: list.wrappedValue.fields(in: model.engine.state)).frame(width: 150)
                }
                Muted("Such as the selected track, so its key lights while it's selected.", size: 12)
                FieldLabel("Icon")
                IconField(icon: list.icon)
                FieldLabel("While the list is empty")
                PBTextField("Nothing listed yet", text: Binding(get: { list.wrappedValue.emptyLabel ?? "" }, set: { list.wrappedValue.emptyLabel = $0.isEmpty ? nil : $0 })).named("While the list is empty")
                let lib = model.library
                ForEach(deck.listProblems(commandExists: { lib.command($0) != nil }), id: \.self) { line in
                    Label(line, systemImage: "exclamationmark.triangle").font(p.ui(12)).foregroundStyle(p.error)
                }
                let state = model.engine.state
                let items = list.wrappedValue.items(in: state)
                Muted(items.isEmpty ? "The list is empty right now." : "Now: \(items.prefix(6).map(\.title).joined(separator: ", "))\(items.count > 6 ? " and \(items.count - 6) more" : ""), on \(deck.listPageCount(state: state)) page\(deck.listPageCount(state: state) == 1 ? "" : "s").", size: 12)
            }
        }
        .padding(20)
        .frame(width: 420)
    }

    func inputPicker(_ title: String, template: String, inputs: [String]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            FieldLabel(title)
            Picker(title, selection: Binding(
                get: { list.wrappedValue.inputs?.first { $0.value == .string(template) }?.key ?? "" },
                set: { key in
                    var m = list.wrappedValue.inputs ?? [:]
                    for (k, v) in m where v == .string(template) { m[k] = nil }
                    if !key.isEmpty { m[key] = .string(template) }
                    list.wrappedValue.inputs = m.isEmpty ? nil : m
                })) {
                Text("No input").tag("")
                ForEach(inputs, id: \.self) { Text($0).tag($0) }
            }.labelsHidden()
        }
    }
}

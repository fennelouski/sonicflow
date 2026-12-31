import SwiftUI
import AppKit
import UniformTypeIdentifiers
import Engine

/// Surface designer: lay out a phone or tablet page with buttons, faders, labels and groups, then open it on a device.
/// The layout model and its rules (grid, touch targets, groups moving their contents) are in Engine/SurfaceLayout.swift.
struct SurfaceDesignerScreen: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p
    @State private var draft: Surface?
    @State private var selectedID: String?
    @State private var dirty = false
    @State private var showLink = false
    @State private var showPresets = false
    /// The item being dragged and where it started, in surface points.
    @State private var dragStart: (id: String, x: Int, y: Int, width: Int, height: Int)?

    var surfaces: [Surface] { model.library.sortedSurfaces }

    var body: some View {
        let _ = model.libraryVersion
        GeometryReader { geo in
            // Too narrow for the list, the canvas and the panel: the list becomes a menu over the canvas.
            let compact = geo.size.width < 900 * min(1.15, max(1, p.textScale))
            HStack(spacing: 0) {
                if !compact || draft == nil {
                    list.frame(width: 250)
                    Rectangle().fill(p.border).frame(width: 1)
                }
                if draft != nil {
                    // Too short for a row or two of items as well: they become a menu, which leaves the height to the canvas.
                    editor(compact: compact, addMenu: compact || geo.size.height < 600 * max(1, p.textScale)).frame(maxWidth: .infinity)
                } else {
                    EmptyState(art: .phone, title: "No surfaces yet", text: "Lay out buttons, faders and labels for a phone or tablet. Start blank or from one of your decks.") {
                        Button("New surface") { newSurface(nil) }.buttonStyle(.pbPrimary)
                        newMenu
                    }.frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
        .washed(.purple, over: p.background)
        .onAppear { if draft == nil { select(surfaces.first) } }
    }

    // MARK: List

    var newMenu: some View {
        Menu {
            ForEach(model.library.sortedDecks.filter { $0.parentID == nil }) { d in
                Button(d.name) { newSurface(d) }
            }
        } label: { MenuLabel("From a deck") }.pbMenu()
    }

    var addSurface: some View {
        Menu {
            Button("Blank surface") { newSurface(nil) }
            Divider()
            ForEach(model.library.sortedDecks.filter { $0.parentID == nil }) { d in
                Button("From \(d.name)") { newSurface(d) }
            }
        } label: { Image(systemName: "plus") }
        .accessibilityLabel("New surface")
    }

    /// The list as a menu, for a narrow window.
    var listMenu: some View {
        HStack(spacing: 8) {
            Menu {
                ForEach(surfaces) { s in Button(s.name) { confirmLeave { select(s) } } }
                if let s = draft {
                    Divider()
                    Button("Duplicate \(s.name)") { duplicate(s) }
                    Button("Delete \(s.name)…", role: .destructive) { delete(s) }
                }
            } label: { MenuLabel("Surfaces", icon: "iphone.gen3") }.pbMenu().accessibilityLabel("Choose a surface")
            addSurface.pbMenu().accessibilityLabel("New surface")
            Spacer(minLength: 0)
            if layerName != "Personal" { Tag(layerName) }
        }
    }

    var list: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                PageTitle(eyebrow: nil, title: "Surfaces", art: .phone)
                Spacer()
                addSurface.pbMenu(.pbSmall).accessibilityLabel("New surface")
            }.padding(.horizontal, 20).padding(.top, 14).padding(.bottom, 12)
            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(surfaces) { s in row(s) }
                }.padding(.horizontal, 10).padding(.bottom, 12)
            }.fadedFoot()
            Muted("Phones show each surface as a tab beside your decks.", size: 12).padding(20)
        }
    }

    func row(_ s: Surface) -> some View {
        let on = draft?.id == s.id
        return Button { confirmLeave { select(s) } } label: {
            HStack(spacing: 10) {
                IconTile(symbol: s.hasLayout ? "slider.vertical.3" : "square.grid.3x2")
                VStack(alignment: .leading, spacing: 1) {
                    Text(s.name).font(p.ui(13.5, on ? .semibold : .medium)).foregroundStyle(p.text).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                    Text(s.hasLayout ? s.device.display : "Deck tabs").font(p.ui(12)).foregroundStyle(p.muted).lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10).padding(.vertical, 7 * p.spacing)
            .selectedBlock(on)
            .contentShape(Rectangle())
        }
        .buttonStyle(.pbPlain)
        .accessibilityAddTraits(on ? .isSelected : [])
        .contextMenu {
            Button("Duplicate") { duplicate(s) }
            Button("Delete", role: .destructive) { delete(s) }
        }
    }

    // MARK: Editor

    var binding: Binding<Surface> {
        Binding(get: { draft ?? Surface(name: "") }, set: { draft = $0; dirty = true })
    }

    func editor(compact: Bool, addMenu: Bool) -> some View {
        let s = binding
        return HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 14) {
                if compact { listMenu }
                HStack(spacing: 8) {
                    ThemedField("Surface name", text: s.name, size: 22, weight: .semibold)
                    if !compact, layerName != "Personal" { Tag(layerName) }
                    Spacer(minLength: 0)
                    if dirty {
                        Button("Revert") { select(model.library.surfaces[s.wrappedValue.id]?.value); model.did("Back to the saved version", .undone) }.buttonStyle(.pb)
                        Button("Save") { save() }.buttonStyle(.pbPrimary).keyboardShortcut("s", modifiers: .command)
                    }
                }
                FlowRows {
                    if addMenu {
                        Menu {
                            ForEach(SurfaceItem.Kind.allCases, id: \.self) { kind in
                                Button { add(kind) } label: { Label(kind.display, systemImage: icon(kind)) }
                            }
                        } label: { MenuLabel("Add", icon: "plus") }.pbMenu().accessibilityLabel("Add item")
                    }
                    Menu {
                        ForEach(SurfaceDevice.allCases, id: \.self) { d in
                            Button("\(d.display) (\(d.size.width) × \(d.size.height))") { s.wrappedValue.changeDevice(to: d) }
                        }
                    } label: { MenuLabel(s.wrappedValue.device.display) }.pbMenu().accessibilityLabel("Screen size")
                    Button(s.wrappedValue.presets.isEmpty ? "Presets" : "Presets (\(s.wrappedValue.presets.count))") { showPresets = true }.buttonStyle(.pb)
                        .popover(isPresented: $showPresets) { SurfacePresetsEditor(surface: s).environment(\.palette, p) }
                        .help("One layout for several inserts, tracks or sends: phones choose a preset above the layout, and {{key}} in labels and command inputs takes its value.")
                    Button { showLink = true } label: {
                        // Fewer words where there's less room.
                        if addMenu { Label("Open", systemImage: "qrcode") } else { Label("Open on a device", systemImage: "qrcode") }
                    }.buttonStyle(.pb).help("Open on a device").accessibilityLabel("Open on a device")
                        .popover(isPresented: $showLink) { linkPopover }
                    if addMenu { duplicateItem }
                }
                if !addMenu { palette }
                canvas
                problems
            }
            .padding(.horizontal, 28).padding(.top, 14).padding(.bottom, 20)
            Group {
                if let id = selectedID, s.wrappedValue.item(id) != nil {
                    SurfaceItemInspector(surface: s, itemID: id) { selectedID = nil }
                } else {
                    VStack(alignment: .leading, spacing: 12) {
                        SectionTitle("Drag onto the screen", art: .phone)
                        CommandDragList(inset: 0)
                        FlowRows(spacing: 14) {
                            keyHint("arrow.up.and.down.and.arrow.left.and.right", "Arrow keys", "Move")
                            keyHint("delete.left", "Delete", "Remove")
                        }
                    }
                    .padding(20)
                }
            }
            .frame(width: 304)
            .background(p.sidebar)
        }
    }

    /// A key and what it does to the selected item.
    func keyHint(_ symbol: String, _ key: String, _ does: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: symbol).font(.system(size: 11, weight: .medium)).foregroundStyle(p.muted)
                .padding(.horizontal, 6).frame(minHeight: 20)
                .overlay(RoundedRectangle(cornerRadius: p.smallCorner).strokeBorder(p.controlBorder))
            Text(does).font(p.ui(12)).foregroundStyle(p.muted)
        }
        .accessibilityElement().accessibilityLabel("\(key): \(does.lowercased()) the selected item")
    }

    var layerName: String {
        guard let id = draft?.id, let item = model.library.surfaces[id] else { return "New surface" }
        return model.layerName(item.layer)
    }

    var palette: some View {
        FlowRows(spacing: 6) {
            ForEach(SurfaceItem.Kind.allCases, id: \.self) { kind in
                Button { add(kind) } label: {
                    Label(kind.display, systemImage: icon(kind)).labelStyle(.titleAndIcon)
                }.buttonStyle(.pbSmall)
            }
            duplicateItem
        }
    }

    @ViewBuilder var duplicateItem: some View {
        if let id = selectedID {
            Button("Duplicate") { duplicate(item: id) }.buttonStyle(.pbSmall)
        }
    }

    func icon(_ kind: SurfaceItem.Kind) -> String {
        switch kind {
        case .button: return "square"
        case .fader: return "slider.vertical.3"
        case .label: return "textformat"
        case .group: return "rectangle.dashed"
        case .image: return "photo"
        case .xyPad: return "dot.square"
        case .textField: return "character.cursor.ibeam"
        case .list: return "list.bullet.rectangle"
        }
    }

    // MARK: Canvas

    var canvas: some View {
        GeometryReader { geo in
            let surface = draft ?? Surface(name: "")
            let w = surface.size.width, h = surface.size.height
            let k = min(geo.size.width / CGFloat(w), geo.size.height / CGFloat(h), 1.25)
            ZStack(alignment: .topLeading) {
                // The screen, with grid dots every 16 points.
                RoundedRectangle(cornerRadius: p.bodyCorner).fill(p.background)
                    .overlay(GridDots(step: CGFloat(Surface.grid * 2) * k, color: p.border))
                    .overlay(RoundedRectangle(cornerRadius: p.bodyCorner).strokeBorder(p.border, lineWidth: 2))
                    .onTapGesture { selectedID = nil } // Quiet: only lets go of the selection.
                ForEach(surface.drawOrder) { item in
                    itemView(item, k: k)
                }
            }
            .frame(width: CGFloat(w) * k, height: CGFloat(h) * k)
            .clipShape(RoundedRectangle(cornerRadius: p.bodyCorner))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .onDrop(of: [.text], isTargeted: nil) { providers, location in
                providers.first?.loadObject(ofClass: NSString.self) { obj, _ in
                    guard let ns = obj as? NSString else { return }
                    let text = ns as String
                    guard text.hasPrefix(DecksScreen.commandDragPrefix) else { return }
                    let commandID = String(text.dropFirst(DecksScreen.commandDragPrefix.count))
                    DispatchQueue.main.async { dropCommand(commandID, at: location, k: k, canvasSize: geo.size, surfaceSize: (w, h)) }
                }
                return true
            }
            .focusable()
            .onKeyPress(.delete) { removeSelected() }
            .onKeyPress(.deleteForward) { removeSelected() }
            .onKeyPress(.upArrow) { nudge(0, -Surface.grid) }
            .onKeyPress(.downArrow) { nudge(0, Surface.grid) }
            .onKeyPress(.leftArrow) { nudge(-Surface.grid, 0) }
            .onKeyPress(.rightArrow) { nudge(Surface.grid, 0) }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Surface canvas")
        }
        .frame(minHeight: 240)
    }

    func itemView(_ item: SurfaceItem, k: CGFloat) -> some View {
        let selected = selectedID == item.id
        // Drawn at the phone's own size, then shrunk whole, so labels fit here as they do there. In a small window the
        // words are a little larger than the phone's, to stay readable.
        var phone = p
        phone.textScale = min(1.45, max(1, 0.68 / k))
        return SurfaceItemPreview(item: item, surfaceID: draft?.id ?? "", state: model.engine.state, selected: selected)
            .environment(\.palette, phone)
            .frame(width: CGFloat(item.width), height: CGFloat(item.height))
            .scaleEffect(k, anchor: .topLeading)
            .frame(width: CGFloat(item.width) * k, height: CGFloat(item.height) * k, alignment: .topLeading)
            .overlay(alignment: .bottomTrailing) {
                if selected {
                    // Resize handle.
                    RoundedRectangle(cornerRadius: 2).fill(p.accent).frame(width: 12, height: 12).offset(x: 5, y: 5)
                        .gesture(DragGesture(minimumDistance: 1).onChanged { g in resize(item, g.translation, k: k) }.onEnded { _ in dragStart = nil })
                        .accessibilityLabel("Resize \(item.label)")
                }
            }
            .offset(x: CGFloat(item.x) * k, y: CGFloat(item.y) * k)
            .help(item.label)
            .onPress(radius: p.radius) { selectedID = item.id }
            .gesture(DragGesture(minimumDistance: 2).onChanged { g in move(item, g.translation, k: k) }.onEnded { _ in dragStart = nil })
            .contextMenu {
                if item.kind == .button, let c = item.commandID { Button("Run now") { model.run(c, trigger: "Surface designer") } }
                Button("Duplicate") { duplicate(item: item.id) }
                Button("Bring to front") { draft?.bringToFront(item.id); dirty = true; model.did("Brought to the front") }
                Button("Delete", role: .destructive) { remove(item.id) }
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("\(item.kind.display) \(item.label)")
            .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }

    var problems: some View {
        let lib = model.library
        let list = (draft?.problems(commandExists: { lib.command($0) != nil },
                                    opensExists: { $0.hasPrefix("surface:") ? lib.surfaces[String($0.dropFirst(8))] != nil : lib.deck($0) != nil })) ?? []
        return Group {
            if list.isEmpty {
                Muted(draft?.hasLayout == true ? "Ready for a phone." : "Empty surfaces show their decks as tabs, as before.", size: 12)
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(list.prefix(6), id: \.self) { line in
                        Label(line, systemImage: "exclamationmark.triangle").font(p.ui(12)).foregroundStyle(p.error)
                    }
                    if list.count > 6 { Muted("And \(list.count - 6) more.", size: 12) }
                }
            }
        }
    }

    var linkPopover: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Open \(draft?.name ?? "this surface") on a phone or tablet").font(p.ui(15, .semibold)).foregroundStyle(p.text)
            if dirty { Muted("Save first, so the phone gets your latest layout.", size: 13) }
            if let id = draft?.id, let link = model.surfaceLink(id) {
                QRCode(text: link, label: "QR code that opens this surface").frame(width: 180, height: 180)
                Text(link).font(p.mono(12)).foregroundStyle(p.accent).textSelection(.enabled)
                Muted(model.pairingCode == nil ? "Paired phones open straight to it. To add a phone, choose Pair in Devices first." : "Scanning also pairs the phone, with the code showing in Devices.", size: 12)
            } else {
                Muted("Turn on phones and tablets in Devices first.", size: 13)
                Button("Open Devices") { showLink = false; model.screen = .connections }.buttonStyle(.pb)
            }
        }
        .padding(20).frame(width: 300)
    }

    // MARK: Gestures

    func move(_ item: SurfaceItem, _ t: CGSize, k: CGFloat) {
        if dragStart?.id != item.id { dragStart = (item.id, item.x, item.y, item.width, item.height); selectedID = item.id }
        guard let start = dragStart else { return }
        draft?.move(item.id, x: start.x + Int(t.width / k), y: start.y + Int(t.height / k))
        dirty = true
    }

    func resize(_ item: SurfaceItem, _ t: CGSize, k: CGFloat) {
        if dragStart?.id != item.id { dragStart = (item.id, item.x, item.y, item.width, item.height) }
        guard let start = dragStart else { return }
        draft?.resize(item.id, width: start.width + Int(t.width / k), height: start.height + Int(t.height / k))
        dirty = true
    }

    func nudge(_ dx: Int, _ dy: Int) -> KeyPress.Result {
        guard let id = selectedID, let it = draft?.item(id) else { return .ignored }
        draft?.move(id, x: it.x + dx, y: it.y + dy); dirty = true
        return .handled
    }

    func removeSelected() -> KeyPress.Result {
        guard let id = selectedID else { return .ignored }
        remove(id)
        return .handled
    }

    func remove(_ id: String) {
        let kind = draft?.item(id)?.kind.display ?? "Item"
        draft?.remove(id); dirty = true
        if selectedID == id { selectedID = nil }
        model.did("\(kind) removed", .removed)
    }

    func duplicate(item id: String) {
        guard let copy = draft?.duplicate(id) else { return }
        dirty = true; selectedID = copy
        model.did("Duplicated", .added)
    }

    func dropCommand(_ commandID: String, at point: CGPoint, k: CGFloat, canvasSize: CGSize, surfaceSize: (Int, Int)) {
        guard draft != nil else { return }
        // The canvas is centred in the space it's given.
        let originX = (canvasSize.width - CGFloat(surfaceSize.0) * k) / 2, originY = (canvasSize.height - CGFloat(surfaceSize.1) * k) / 2
        let id = draft!.add(.button, label: model.library.displayName(commandID) ?? commandID, commandID: commandID)
        let size = SurfaceItem.Kind.button.defaultSize
        draft!.move(id, x: Int((point.x - originX) / k) - size.width / 2, y: Int((point.y - originY) / k) - size.height / 2)
        dirty = true; selectedID = id
        model.did("Added a button", .added)
    }

    func add(_ kind: SurfaceItem.Kind) {
        guard draft != nil else { return }
        selectedID = draft!.add(kind)
        dirty = true
        model.did("\(kind.display) added", .added)
    }

    // MARK: Files

    func select(_ s: Surface?) { draft = s; selectedID = nil; dirty = false }

    func confirmLeave(_ then: () -> Void) {
        if dirty {
            let alert = NSAlert()
            alert.messageText = "Save changes to \(draft?.name ?? "this surface")?"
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
        guard let s = draft else { return }
        let layer = model.library.surfaces[s.id]?.layer ?? .personal
        if case .pack = layer { model.save(s, layer: .personal) } else { model.save(s, layer: layer) }
        dirty = false
    }

    func newSurface(_ deck: Deck?) {
        confirmLeave {
            var s = deck.map { Surface.fromDeck($0) } ?? Surface(name: "New surface")
            if deck == nil { s.add(.label, label: "New surface") }
            model.save(s, saying: "Made \(s.name)", .added)
            select(s)
        }
    }

    func duplicate(_ s: Surface) {
        var c = s
        c.id = IDGenerator.make(); c.name = s.name + " copy"
        c.items = c.items.map { var i = $0; i.id = IDGenerator.make(); return i }
        model.save(c, saying: "Made \(c.name)", .added); select(c)
    }

    func delete(_ s: Surface) {
        let alert = NSAlert()
        alert.messageText = "Delete \(s.name)?"
        alert.informativeText = "Phones stop showing it. Its commands stay in the library."
        alert.addButton(withTitle: "Delete"); alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        do { try model.library.deleteSurface(s.id); model.reload(); if draft?.id == s.id { select(surfaces.first) }; model.did("Deleted \(s.name)", .removed) }
        catch { model.toast = "Couldn't delete: \(error.localizedDescription)" }
    }
}

/// Dots on the canvas, one per grid step.
struct GridDots: View {
    let step: CGFloat
    let color: Color
    var body: some View {
        Canvas { ctx, size in
            guard step > 3 else { return }
            var y = step
            while y < size.height {
                var x = step
                while x < size.width {
                    ctx.fill(Path(ellipseIn: CGRect(x: x - 0.75, y: y - 0.75, width: 1.5, height: 1.5)), with: .color(color))
                    x += step
                }
                y += step
            }
        }
        .accessibilityHidden(true)
    }
}

/// One item drawn as phones draw it.
struct SurfaceItemPreview: View {
    @Environment(\.palette) var p
    @Environment(AppModel.self) private var model: AppModel?
    let item: SurfaceItem
    var surfaceID = ""
    let state: [String: JSONValue]
    var selected = false

    var body: some View {
        let outline = RoundedRectangle(cornerRadius: p.radius)
        let ring = selected ? p.accent : p.border
        switch item.kind {
        case .xyPad:
            let keys = SurfaceItem.xyStateKeys(surfaceID: surfaceID, itemID: item.id)
            let x = state[keys.x]?.doubleValue ?? 0.5, y = state[keys.y]?.doubleValue ?? 0.5
            VStack(spacing: 4) {
                Text(item.label.isEmpty ? "XY pad" : item.label).font(p.ui(11, .semibold)).foregroundStyle(p.text).lineLimit(1)
                GeometryReader { g in
                    ZStack(alignment: .topLeading) {
                        RoundedRectangle(cornerRadius: p.smallCorner).fill(p.background).overlay(RoundedRectangle(cornerRadius: p.smallCorner).strokeBorder(p.border))
                        Circle().fill(item.color.map { Color(hex: $0) } ?? p.accent).frame(width: 18, height: 18)
                            .offset(x: g.size.width * x - 9, y: g.size.height * (1 - y) - 9)
                    }
                }
                if item.commandID == nil { Text("No command").font(p.label(11)).foregroundStyle(p.error) }
            }
            .padding(6).frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(p.surface, in: outline)
            .overlay(outline.strokeBorder(ring, lineWidth: selected ? 2 : 1))
        case .textField:
            VStack(alignment: .leading, spacing: 3) {
                if !item.label.isEmpty { Text(item.label).font(p.ui(11, .semibold)).foregroundStyle(p.text).lineLimit(1) }
                HStack(spacing: 4) {
                    Text(item.keyboard == .timecode ? "00:00:00:00" : item.keyboard == .number ? "123" : "Type here")
                        .font(p.mono(11)).foregroundStyle(p.muted).lineLimit(1)
                        .padding(.horizontal, 6).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                        .background(p.background, in: RoundedRectangle(cornerRadius: p.smallCorner)).overlay(RoundedRectangle(cornerRadius: p.smallCorner).strokeBorder(p.border))
                    Text("Go").font(p.ui(12, .semibold)).foregroundStyle(p.onAccent)
                        .frame(width: 40).frame(maxHeight: .infinity)
                        .background(item.color.map { Color(hex: $0) } ?? p.accent, in: RoundedRectangle(cornerRadius: p.smallCorner))
                }
                if item.commandID == nil { Text("No command").font(p.label(11)).foregroundStyle(p.error) }
            }
            .padding(4).frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay(outline.strokeBorder(selected ? p.accent : .clear, lineWidth: 2))
        case .image:
            Group {
                if let icon = item.icon, !icon.isEmpty {
                    DeckIcon(name: icon, base: model?.library.root, size: CGFloat(min(item.width, item.height)) * 0.8)
                        .foregroundStyle(item.textColor.map { Color(hex: $0) } ?? p.text)
                } else {
                    Image(systemName: "photo").foregroundStyle(p.muted)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(item.color.map { Color(hex: $0) } ?? .clear, in: outline)
            .overlay(outline.strokeBorder(selected ? p.accent : (item.icon == nil ? p.border : .clear), lineWidth: selected ? 2 : 1))
        case .list:
            let rows = item.list?.rows(in: state) ?? []
            VStack(alignment: .leading, spacing: 3) {
                if rows.isEmpty {
                    Text(item.list?.emptyLabel ?? "Nothing listed yet").font(p.ui(12)).foregroundStyle(p.muted)
                }
                ForEach(Array(rows.prefix(max(1, item.height / 34)).enumerated()), id: \.offset) { _, r in
                    Text(r.item.title).font(p.ui(13, .semibold)).lineLimit(1)
                        .foregroundStyle(r.selected ? Color(hex: DeckList.selectedTextColor) : p.text)
                        .padding(.horizontal, 8).frame(maxWidth: .infinity, minHeight: 28, alignment: .leading)
                        .background(r.selected ? Color(hex: DeckList.selectedColor) : p.background, in: RoundedRectangle(cornerRadius: p.smallCorner))
                }
                Spacer(minLength: 0)
                if (item.list?.stateKey ?? "").isEmpty || (item.list?.commandID ?? "").isEmpty {
                    Text("Needs a list and a command").font(p.label(11)).foregroundStyle(p.error)
                }
            }
            .padding(6).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(item.color.map { Color(hex: $0) } ?? p.surface, in: outline)
            .overlay(outline.strokeBorder(ring, lineWidth: selected ? 2 : 1))
        case .group:
            VStack(alignment: .leading) {
                if !item.label.isEmpty { GroupLabel(item.label) }
                Spacer(minLength: 0)
            }
            .padding(8).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .overlay(outline.strokeBorder(selected ? p.accent : (item.color.map { Color(hex: $0) } ?? p.border), lineWidth: selected ? 2 : 1))
        case .label:
            let l = item.asDeckButton.resolvedIgnoringFailure(with: state)
            Text(SurfaceItem.liveText(l.label, state: state)).font(p.ui(15, .semibold)).foregroundStyle(l.textColor.map { Color(hex: $0) } ?? p.text)
                .lineLimit(2).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading).padding(.horizontal, 4)
                .background(l.color.map { Color(hex: $0) } ?? .clear, in: outline)
                .overlay(outline.strokeBorder(selected ? p.accent : .clear, lineWidth: 2))
        case .fader:
            let value = item.relative == true ? 0.5 : min(1, max(0, state[item.valueStateKey(surfaceID: surfaceID)]?.doubleValue ?? 0.7))
            VStack(spacing: 4) {
                Text(item.label.isEmpty ? "Fader" : item.label).font(p.ui(11, .semibold)).foregroundStyle(p.text).lineLimit(1)
                GeometryReader { g in
                    ZStack(alignment: .bottom) {
                        Capsule().fill(p.background).overlay(Capsule().strokeBorder(p.border))
                        Capsule().fill(item.color.map { Color(hex: $0) } ?? p.accent).frame(height: g.size.height * value)
                    }
                    .frame(width: 10).frame(maxWidth: .infinity)
                }
                Text(item.relative == true ? "Springs back" : (item.valueFormat ?? .percent).text(value)).font(p.label(11)).foregroundStyle(p.muted).lineLimit(1)
                if item.commandID == nil { Text("No command").font(p.label(11)).foregroundStyle(p.error) }
            }
            .padding(6).frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(p.surface, in: outline)
            .overlay(outline.strokeBorder(ring, lineWidth: selected ? 2 : 1))
        case .button:
            let b = item.asDeckButton.resolved(with: state)
            let fg = b.ink.map { Color(hex: $0) } ?? p.text
            VStack(spacing: 4) {
                if let icon = b.icon { KeyIcon(name: icon, base: model?.library.root, tile: b.color == nil, size: 28).foregroundStyle(fg) }
                Text(SurfaceItem.liveText(b.label, state: state)).font(p.label(13)).foregroundStyle(fg).multilineTextAlignment(.center).lineLimit(3).minimumScaleFactor(0.7)
                if let o = item.opens { Text("Opens " + (o.hasPrefix("surface:") ? "surface" : "deck")).font(p.label(11)).foregroundStyle(p.muted) }
                else if item.commandID == nil { Text("No command").font(p.label(11)).foregroundStyle(p.error) }
            }
            .padding(6).frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(KeyCapFill(color: b.color.map { Color(hex: $0) }, icon: b.icon, radius: p.cardCorner))
            .overlay(RoundedRectangle(cornerRadius: p.cardCorner).strokeBorder(selected || !p.isDark ? ring : .clear, lineWidth: selected ? 2 : 1))
        }
    }
}

/// Edits the selected item: what it says, what it runs, how it looks and exactly where it sits.
struct SurfaceItemInspector: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p
    @Binding var surface: Surface
    let itemID: String
    var onRemove: () -> Void

    var item: Binding<SurfaceItem> {
        Binding(get: { surface.item(itemID) ?? SurfaceItem(id: itemID, kind: .label) },
                set: { new in if let i = surface.items.firstIndex(where: { $0.id == itemID }) { surface.items[i] = new } })
    }

    var body: some View {
        let it = item
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                GroupLabel(it.wrappedValue.kind.display)
                FieldLabel(it.wrappedValue.kind == .group ? "Title" : "Label")
                PBTextField(it.wrappedValue.kind == .label ? "Text" : "Label", text: it.label)
                if it.wrappedValue.kind == .button {
                    FieldLabel("When pressed")
                    Picker("When pressed", selection: Binding(get: { it.wrappedValue.opens ?? "" }, set: { it.wrappedValue.opens = $0.isEmpty ? nil : $0 })) {
                        Text("Runs a command").tag("")
                        Section("Shows a deck") {
                            ForEach(model.library.decks.values.map(\.value).sorted { $0.name < $1.name }) { d in Text(d.name).tag(d.id) }
                        }
                        Section("Shows a surface") {
                            ForEach(model.library.sortedSurfaces.filter { $0.id != surface.id }) { s in Text(s.name).tag("surface:" + s.id) }
                        }
                    }
                    .labelsHidden()
                }
                if it.wrappedValue.kind.runsCommand && it.wrappedValue.kind != .list && (it.wrappedValue.kind == .fader || it.wrappedValue.opens == nil) {
                    FieldLabel(it.wrappedValue.kind == .button ? "Runs" : it.wrappedValue.kind == .textField ? "Go runs" : "Runs as it moves")
                    CommandPicker(commandID: it.commandID) { title in
                        if it.wrappedValue.label.isEmpty, let title { it.wrappedValue.label = title }
                    }
                    if it.wrappedValue.kind == .fader {
                        CheckRow("Springs back to the middle", isOn: Binding(get: { it.wrappedValue.relative == true }, set: { it.wrappedValue.relative = $0 ? true : nil }))
                        if it.wrappedValue.relative == true {
                            Muted("For nudging and jog. The command gets how far the fader moved since it last ran: {{surfaceDelta}}, from -1 to 1, {{surfaceDelta127}}, in whole steps of 1/127, and {{surfaceSteps}}, in whole steps of the count below (a tiny move can be 0; the rest carries over). It runs about 15 times a second while it moves, never twice at once: moves made while it runs add up for the next run.", size: 12)
                            HStack {
                                number("Steps across the whole fader", it.wrappedValue.stepsPerTravel ?? SurfaceItem.defaultStepsPerTravel) {
                                    it.wrappedValue.stepsPerTravel = $0 == SurfaceItem.defaultStepsPerTravel ? nil : min(1000, max(1, $0))
                                }
                            }
                        } else {
                            Muted("The command gets {{surfaceValue}}, from 0 to 1, and {{surfaceValue127}}, from 0 to 127. While the fader moves it runs about 15 times a second, and the last position always runs.", size: 12)
                        }
                    }
                    if it.wrappedValue.kind == .fader {
                        FieldLabel("When let go, runs")
                        CommandPicker(commandID: it.releaseCommandID)
                        Muted(it.wrappedValue.relative == true ? "Optional. Runs once when your finger lifts, with {{surfaceDelta}} and {{surfaceDelta127}} for how far the whole drag moved." : "Optional. Runs once when your finger lifts, after the last move, with the final {{surfaceValue}} and {{surfaceValue127}}.", size: 12)
                    }
                    if it.wrappedValue.kind == .fader && it.wrappedValue.relative != true {
                        FieldLabel("Value key")
                        PBTextField("surface.\(surface.id).\(it.wrappedValue.id)", text: Binding(get: { it.wrappedValue.valueKey ?? "" }, set: { it.wrappedValue.valueKey = $0.isEmpty ? nil : $0 }), mono: true).named("Value key")
                        Muted("Optional. The state key that holds the fader's position, from 0 to 1. A script or command that sets it, such as state.set mix.vocal 0.75, moves the fader on every phone.", size: 12)
                    }
                    if it.wrappedValue.kind == .textField {
                        FieldLabel("Keyboard")
                        Picker("Keyboard", selection: Binding(get: { it.wrappedValue.keyboard ?? .text }, set: { it.wrappedValue.keyboard = $0 == .text ? nil : $0 })) {
                            ForEach(SurfaceItem.Keyboard.allCases, id: \.self) { k in Text(k.display).tag(k) }
                        }
                        .labelsHidden()
                        Muted("Go runs the command with what was typed as {{surfaceText}}, such as a bar number for Go to bar or a marker name. The last text sent is kept in surface.\(surface.id).\(it.wrappedValue.id), so a label can show it.", size: 12)
                    }
                    if it.wrappedValue.kind == .xyPad {
                        Muted("The command gets {{surfaceX}} and {{surfaceY}}, from 0 to 1 (Y is 0 at the bottom), and {{surfaceX127}} and {{surfaceY127}}, from 0 to 127. It runs about 15 times a second while the point moves, and the last point always runs.", size: 12)
                    }
                    if it.wrappedValue.kind == .fader && it.wrappedValue.relative != true {
                        CheckRow("Moves from where it is", isOn: Binding(get: { it.wrappedValue.touch == .drag }, set: { it.wrappedValue.touch = $0 ? .drag : nil }))
                        Muted(it.wrappedValue.touch == .drag ? "A touch leaves the fader where it is; it then moves by as much as your finger does. Use this for levels, so a touch never makes them jump." : "A touch moves the fader straight to your finger.", size: 12)
                        FieldLabel("Value reads as")
                        Picker("Value reads as", selection: Binding(get: { it.wrappedValue.valueFormat ?? .percent }, set: { it.wrappedValue.valueFormat = $0 == .percent ? nil : $0 })) {
                            ForEach(SurfaceItem.ValueFormat.allCases, id: \.self) { f in Text("\(f.display) (\(f.text(0.75)))").tag(f) }
                        }
                        .labelsHidden()
                    }
                }
                if it.wrappedValue.kind == .list {
                    SurfaceListFields(list: Binding(get: { it.wrappedValue.list ?? DeckList(stateKey: "", commandID: "") }, set: { it.wrappedValue.list = $0 }))
                }
                if it.wrappedValue.kind == .button || it.wrappedValue.kind == .image {
                    FieldLabel(it.wrappedValue.kind == .image ? "Picture" : "Icon")
                    IconField(icon: it.icon, placeholder: it.wrappedValue.kind == .image ? "A file path in the library, such as personal/icons/booth.png, or sf:mic" : "sf:mic, an emoji, or a file path")
                }
                HStack {
                    colorPicker(it.wrappedValue.kind == .group ? "Outline" : it.wrappedValue.kind == .fader ? "Fill" : "Color",
                                Binding(get: { it.wrappedValue.color }, set: { it.wrappedValue.color = $0 }))
                    if it.wrappedValue.kind != .fader {
                        colorPicker("Text", Binding(get: { it.wrappedValue.textColor }, set: { it.wrappedValue.textColor = $0 }))
                    }
                }
                if it.wrappedValue.kind == .button || it.wrappedValue.kind == .label {
                    Muted("Put a state key in the label to show its value, like {{protools.tempo ?? –}}.", size: 12)
                    StateRulesEditor(rules: Binding(get: { it.wrappedValue.stateRules ?? [] }, set: { it.wrappedValue.stateRules = $0.isEmpty ? nil : $0 }), commandID: it.wrappedValue.commandID)
                }
                FieldLabel("Position and size, in points")
                HStack(spacing: 8) {
                    number("X", it.wrappedValue.x) { surface.move(itemID, x: $0, y: it.wrappedValue.y) }
                    number("Y", it.wrappedValue.y) { surface.move(itemID, x: it.wrappedValue.x, y: $0) }
                }
                HStack(spacing: 8) {
                    number("W", it.wrappedValue.width) { surface.resize(itemID, width: $0, height: it.wrappedValue.height) }
                    number("H", it.wrappedValue.height) { surface.resize(itemID, width: it.wrappedValue.width, height: $0) }
                }
                if it.wrappedValue.kind == .group { Muted("Moving a group moves everything inside it.", size: 12) }
                Button("Delete \(it.wrappedValue.kind.rawValue)", role: .destructive) { surface.remove(itemID); onRemove() }.buttonStyle(.pbSmall)
            }
            .padding(20)
        }
    }

    func number(_ title: String, _ value: Int, set: @escaping (Int) -> Void) -> some View {
        HStack(spacing: 4) {
            Text(title).font(p.label(12)).foregroundStyle(p.muted)
            TextField(title, value: Binding(get: { value }, set: set), format: .number)
                .textFieldStyle(.roundedBorder).frame(width: 70).accessibilityLabel(title == "W" ? "Width" : title == "H" ? "Height" : title)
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
}

/// The presets a phone chooses between above the layout: a table of names and the values each sets. A label of
/// "Bypass {{slot}}", or a command input of {{insert}}, takes the chosen preset's value.
struct SurfacePresetsEditor: View {
    @Environment(\.palette) var p
    @Binding var surface: Surface
    @State private var newKey = ""

    var body: some View {
        let keys = surface.presetKeys
        VStack(alignment: .leading, spacing: 12) {
            Text("Presets for \(surface.name.isEmpty ? "this surface" : surface.name)").font(p.ui(15, .semibold)).foregroundStyle(p.text)
            Muted("Phones show the presets as buttons above the layout. Write {{key}} in a label, or in a command's input, and it takes the chosen preset's value: \"Bypass {{slot}}\" reads Bypass B under Insert B.", size: 12)
            if surface.presets.isEmpty {
                Muted("No presets yet: the layout always does the same thing.", size: 12)
            } else {
                ScrollView([.horizontal, .vertical]) {
                    Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 6) {
                        GridRow {
                            GroupLabel("Name")
                            ForEach(keys, id: \.self) { k in
                                HStack(spacing: 4) {
                                    GroupLabel(k)
                                    Button { surface.removePresetKey(k) } label: { Image(systemName: "xmark.circle") }
                                        .buttonStyle(.pbPlain).foregroundStyle(p.muted).accessibilityLabel("Remove \(k) from every preset")
                                }
                            }
                            Color.clear.frame(width: 1, height: 1)
                        }
                        ForEach(surface.presets.indices, id: \.self) { i in
                            GridRow {
                                PBTextField("Name", text: Binding(get: { surface.presets.indices.contains(i) ? surface.presets[i].name : "" },
                                                            set: { if surface.presets.indices.contains(i) { surface.presets[i].name = $0 } }))
                                    .frame(width: 130)
                                ForEach(keys, id: \.self) { k in
                                    PBTextField(k, text: Binding(get: { surface.presets.indices.contains(i) ? surface.presets[i].values[k].map(SurfacePreset.text) ?? "" : "" },
                                                                 set: { if surface.presets.indices.contains(i) { surface.presets[i].values[k] = SurfacePreset.value(typed: $0) } }), mono: true)
                                        .frame(width: 96)
                                }
                                HStack(spacing: 4) {
                                    Button { if i > 0 { surface.presets.swapAt(i, i - 1) } } label: { Image(systemName: "arrow.up") }
                                        .disabled(i == 0).accessibilityLabel("Move \(surface.presets[i].name) up")
                                    Button { surface.presets.remove(at: i) } label: { Image(systemName: "trash") }
                                        .accessibilityLabel("Remove \(surface.presets[i].name)")
                                }.buttonStyle(.pbPlain).foregroundStyle(p.muted)
                            }
                        }
                    }
                }
                .frame(maxHeight: 320)
            }
            HStack(spacing: 8) {
                Button("Add preset") { surface.addPreset() }.buttonStyle(.pbSmall)
                if !surface.presets.isEmpty {
                    PBTextField("New key, such as slot", text: $newKey, mono: true, onSubmit: addKey).frame(width: 170)
                    Button("Add key", action: addKey).buttonStyle(.pbSmall)
                        .disabled(newKey.trimmingCharacters(in: .whitespaces).isEmpty || keys.contains(newKey.trimmingCharacters(in: .whitespaces)))
                }
            }
            ForEach(surface.presetProblems, id: \.self) { line in
                Label(line, systemImage: "exclamationmark.triangle").font(p.ui(12)).foregroundStyle(p.error)
            }
            Muted("A phone starts on the first preset, and every phone shows the same choice. Commands get the values as inputs, so a key with the same name as a command's input fills it.", size: 12)
        }
        .padding(20)
        .frame(minWidth: 460, maxWidth: 760)
    }

    func addKey() {
        let k = newKey.trimmingCharacters(in: .whitespaces)
        guard !k.isEmpty, !surface.presetKeys.contains(k) else { return }
        surface.addPresetKey(k)
        newKey = ""
    }
}

/// Where a surface list's rows come from and what tapping one runs: the same settings as a deck's keys from a list.
struct SurfaceListFields: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p
    @Binding var list: DeckList

    var fields: [String] { list.fields(in: model.engine.state) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            FieldLabel("Rows from state key")
            PBTextField("such as protools.markers", text: $list.stateKey, mono: true).named("Rows from state key")
            Muted("A list of names, or of objects with a title or name, that a script, a State set step or OSC replies keep up to date. The list scrolls on the phone.", size: 12)
            FieldLabel("Tapping a row runs")
            CommandPicker(commandID: Binding(get: { list.commandID.isEmpty ? nil : list.commandID }, set: { list.commandID = $0 ?? "" }))
            Muted("The command gets {{itemTitle}}, {{itemIndex}} (its place, from 1), {{itemIndex0}} and an object's own fields, such as {{number}}.", size: 12)
            // The command's own inputs, filled from the row: Go to memory location's location from {{number}}, say.
            if let command = model.library.command(list.commandID), !command.inputs.isEmpty {
                FieldLabel("Its inputs, from the row")
                ForEach(command.inputs, id: \.key) { input in
                    HStack(spacing: 8) {
                        Text(input.prompt).font(p.ui(13)).foregroundStyle(p.text).frame(width: 120, alignment: .leading)
                        PBTextField(fields.first.map { "such as {{\($0)}}" } ?? "such as {{itemTitle}}",
                                    text: Binding(get: { list.inputs?[input.key]?.stringValue ?? "" },
                                                  set: { v in
                                                      var all = list.inputs ?? [:]
                                                      all[input.key] = v.isEmpty ? nil : .string(v)
                                                      list.inputs = all.isEmpty ? nil : all
                                                  }), mono: true).named("Its inputs, from the row")
                    }
                }
                ForEach(list.unfilledInputs(command).filter { input in !fields.contains(input.key) }, id: \.key) { input in
                    Label("Fill \(input.prompt) from the row, or every tap asks for it on the Mac.", systemImage: "exclamationmark.triangle")
                        .font(p.ui(12)).foregroundStyle(p.error)
                }
            }
            FieldLabel("Light the row named by state key")
            HStack(spacing: 8) {
                PBTextField("Optional, such as protools.selectedTrack", text: Binding(get: { list.selectedKey ?? "" }, set: { list.selectedKey = $0.isEmpty ? nil : $0 }), mono: true).named("Light the row named by state key")
                ListLitPicker(selectedValue: $list.selectedValue, fields: fields).frame(width: 140)
            }
            FieldLabel("While the list is empty")
            PBTextField("Nothing listed yet", text: Binding(get: { list.emptyLabel ?? "" }, set: { list.emptyLabel = $0.isEmpty ? nil : $0 })).named("While the list is empty")
            let items = list.items(in: model.engine.state)
            Muted(items.isEmpty ? "The list is empty right now." : "Now: \(items.prefix(6).map(\.title).joined(separator: ", "))\(items.count > 6 ? " and \(items.count - 6) more" : "").", size: 12)
        }
    }
}

/// What a list's lit-row state key holds: the item's name, its place, or one of an object item's own fields, such as
/// a marker's number. A value the list already holds stays offered.
struct ListLitPicker: View {
    @Binding var selectedValue: JSONValue?
    let fields: [String]

    var body: some View {
        let current = selectedValue?.stringValue ?? "{{itemTitle}}"
        let builtIn = ["{{itemTitle}}", "{{itemIndex}}", "{{itemIndex0}}"]
        let more = Array(Set(fields.map { "{{\($0)}}" } + [current])).filter { !builtIn.contains($0) }.sorted()
        Picker("Holds", selection: Binding(get: { current }, set: { selectedValue = $0 == "{{itemTitle}}" ? nil : .string($0) })) {
            Text("the name").tag("{{itemTitle}}")
            Text("its place, from 1").tag("{{itemIndex}}")
            Text("its place, from 0").tag("{{itemIndex0}}")
            ForEach(more, id: \.self) { v in Text("its \(v.trimmingCharacters(in: CharacterSet(charactersIn: "{}")))").tag(v) }
        }.labelsHidden()
    }
}

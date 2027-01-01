import SwiftUI
import Remote
import SurfaceWire

/// A surface from the Mac's designer, scaled to fit.
struct SurfaceScreen: View {
    @Environment(RemoteStore.self) private var store
    @Environment(\.look) private var look
    @Environment(\.accessibilityReduceMotion) private var still
    @Namespace private var bar
    let view: SurfaceSnapshot.SurfaceView

    var body: some View {
        VStack(spacing: 10) {
            if let presets = view.presets, !presets.isEmpty { presetBar(presets) }
            GeometryReader { room in
                let w = CGFloat(max(1, view.width)), h = CGFloat(max(1, view.height))
                let k = max(0.01, min(room.size.width / w, room.size.height / h))
                ZStack(alignment: .topLeading) {
                    ForEach(view.items, id: \.id) { it in
                        item(it).frame(width: CGFloat(it.width), height: CGFloat(it.height)).offset(x: CGFloat(it.x), y: CGFloat(it.y))
                    }
                }
                .frame(width: w, height: h, alignment: .topLeading)
                .scaleEffect(k)
                .frame(width: room.size.width, height: room.size.height)
            }
        }
    }

    private func presetBar(_ presets: [String]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(presets, id: \.self) { name in
                    let on = name == view.preset
                    Button { if !on { store.tick(); store.send(.preset(surfaceID: view.id, name: name)) } } label: {
                        Text(name).font(.subheadline.weight(.semibold)).padding(.horizontal, 14).frame(minHeight: 44)
                            .foregroundStyle(on ? look.text : look.muted)
                            .background { if on { Color.clear.lit(Capsule(), up: true).matchedGeometryEffect(id: "chosen", in: bar) } }
                            .contentShape(Capsule())
                    }
                    .buttonStyle(PressStyle()).accessibilityLabel("\(name) preset").accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            .dims()
            .padding(.horizontal)
            .animation(.move.unless(still), value: view.preset)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private func item(_ it: SurfaceSnapshot.LayoutItem) -> some View {
        let ink = Color(hex: it.textColor) ?? look.text
        switch it.kind {
        case "group":
            RoundedRectangle(cornerRadius: look.cardCorner).strokeBorder(Color(hex: it.color) ?? look.border)
                .overlay(alignment: .topLeading) { Text(it.label).sized(13).foregroundStyle(Color(hex: it.textColor) ?? look.muted).padding(8) }
                .dims()
                .allowsHitTesting(false)
        case "label":
            Text(it.label).sized(15).minimumScaleFactor(0.6).foregroundStyle(ink)
                .frame(maxWidth: .infinity, maxHeight: .infinity).background(Color(hex: it.color) ?? .clear, in: RoundedRectangle(cornerRadius: look.cardCorner))
                .dims().allowsHitTesting(false)
        case "image":
            picture(it).foregroundStyle(ink).frame(maxWidth: .infinity, maxHeight: .infinity).background(Color(hex: it.color) ?? .clear, in: RoundedRectangle(cornerRadius: look.cardCorner))
                .dims().allowsHitTesting(false).accessibilityLabel(it.label).accessibilityHidden(it.label.isEmpty)
        case "fader": FaderControl(surfaceID: view.id, item: it)
        case "xyPad": PadControl(surfaceID: view.id, item: it)
        case "textField": FieldControl(surfaceID: view.id, item: it)
        case "list": ListControl(surfaceID: view.id, item: it)
        case "button":
            Button {
                if let opens = it.opens { store.select(opens) } else { store.tick(); store.send(.pressItem(surfaceID: view.id, itemID: it.id), from: KeyID.surface(view.id, it.id)) }
            } label: {
                KeyFace(label: it.label, icon: it.icon, color: it.color, textColor: it.textColor, active: it.active ?? false, failed: it.failed ?? false,
                        running: it.running ?? false, opens: it.opens != nil, flash: store.flashes[KeyID.surface(view.id, it.id)])
            }
            .buttonStyle(PressStyle())
        default: EmptyView() // A kind this version doesn't know.
        }
    }

    @ViewBuilder private func picture(_ it: SurfaceSnapshot.LayoutItem) -> some View {
        if let name = it.icon, !name.hasPrefix("sf:"), let p = KeyPictures.image(store.remote.snapshot?.icons?[name]) { Image(uiImage: p).resizable().scaledToFit() }
        else { KeyIcon(name: it.icon, tile: false, size: CGFloat(min(it.width, it.height)), picture: CGFloat(min(it.width, it.height))) }
    }
}

/// At most about 30 messages a second while a finger moves. The last one always goes.
@MainActor final class SendPacer {
    private var last = ContinuousClock.now - .seconds(1)
    private var waiting: Task<Void, Never>?
    func callAsFunction(_ action: @escaping @MainActor () -> Void) {
        waiting?.cancel()
        let gap = Duration.milliseconds(33) - (.now - last)
        if gap <= .zero { last = .now; action(); return }
        waiting = Task { try? await Task.sleep(for: gap); if !Task.isCancelled { last = .now; action() } }
    }
    /// Drops the message being held back; the caller sends its own.
    func flush() { waiting?.cancel(); waiting = nil }
}

struct FaderControl: View {
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(RemoteStore.self) private var store
    @Environment(\.look) private var look
    let surfaceID: String
    let item: SurfaceSnapshot.LayoutItem
    @State private var drag: FaderDrag?
    @State private var sentTotal = 0.0
    /// Touches while the Mac is out of reach, which shake it.
    @State private var refusals = 0
    @State private var pacer = SendPacer()
    @GestureState private var touching = false

    private var vertical: Bool { item.height >= item.width }
    private var relative: Bool { item.relative == true }
    private var value: Double { drag?.value ?? (relative ? 0.5 : item.value ?? 0) }
    private var readout: String { relative ? FaderText.moved(drag?.total ?? 0) : FaderText.text(item.format, value) }

    var body: some View {
        let layout = vertical ? AnyLayout(VStackLayout(spacing: 6)) : AnyLayout(HStackLayout(spacing: 8))
        layout {
            Text(item.label).sized(13).lineLimit(1).minimumScaleFactor(0.7)
            track
            Text(readout).monospacedDigit().sized(13, .medium).foregroundStyle(look.muted).lineLimit(1).minimumScaleFactor(0.7)
        }
        .foregroundStyle(Color(hex: item.textColor) ?? look.text)
        .padding(8)
        .lit(RoundedRectangle(cornerRadius: look.cardCorner))
        .dims().modifier(Shake(count: refusals))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(item.label.isEmpty ? "Fader" : item.label)
        .accessibilityValue(readout)
        .accessibilityAdjustableAction { direction in
            let d = direction == .increment ? 0.05 : -0.05
            if relative { store.send(.nudge(surfaceID: surfaceID, itemID: item.id, delta: d)) }
            else { store.send(.fader(surfaceID: surfaceID, itemID: item.id, value: min(1, max(0, value + d)))) }
        }
    }

    private var track: some View {
        GeometryReader { g in
            let length = vertical ? g.size.height : g.size.width, thumb: CGFloat = 26
            let travel = max(1, length - thumb), at = travel * value
            ZStack(alignment: vertical ? .bottom : .leading) {
                Capsule().fill(look.well).frame(width: vertical ? 10 : nil, height: vertical ? nil : 10)
                if relative { Capsule().fill(look.muted).frame(width: vertical ? 22 : 2, height: vertical ? 2 : 22).frame(maxWidth: .infinity, maxHeight: .infinity) }
                else { Capsule().fill(Color(hex: item.color) ?? look.accent).frame(width: vertical ? 10 : at + thumb / 2, height: vertical ? at + thumb / 2 : 10) }
                RoundedRectangle(cornerRadius: look.smallCorner).fill(look.text)
                    .overlay { RoundedRectangle(cornerRadius: look.smallCorner).fill(LinearGradient(colors: [.clear, .black.opacity(0.2)], startPoint: .top, endPoint: .bottom)) }
                    .frame(width: vertical ? min(48, g.size.width) : thumb, height: vertical ? thumb : min(48, g.size.height))
                    // It grows under the finger.
                    .scaleEffect(touching && !still ? 1.15 : 1).brightness(touching ? 0.1 : 0)
                    .animation(.press, value: touching)
                    .shadow(radius: 3, y: 2)
                    .offset(x: vertical ? 0 : at, y: vertical ? -at : 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).updating($touching) { _, on, _ in on = true }.onChanged { g in
                let p = vertical ? (length - thumb / 2 - g.location.y) / travel : (g.location.x - thumb / 2) / travel
                move(to: p)
            })
            // Also runs when iOS takes the touch away, which a gesture's own end doesn't.
            .onChange(of: touching) { was, now in
                if now && !store.isConnected { refusals += 1; store.refuse() }
                if was && !now { end() }
            }
        }
    }

    private func move(to finger: Double) {
        guard drag != nil || store.isConnected else { return }
        var d = drag ?? FaderDrag(mode: relative ? .relative : item.touch == "drag" ? .drag : .jump, value: item.value ?? 0)
        if drag == nil { store.touchBegan(); sentTotal = 0 }
        let changed = d.move(to: finger)
        drag = d
        if changed { pacer { sendNow() } }
    }

    private func sendNow() {
        guard let d = drag else { return }
        if relative {
            // Moves held back by the pacer add up.
            let delta = ((d.total - sentTotal) * 1000).rounded() / 1000
            sentTotal += delta
            if delta != 0 { store.send(.nudge(surfaceID: surfaceID, itemID: item.id, delta: delta)) }
        } else { store.send(.fader(surfaceID: surfaceID, itemID: item.id, value: d.value)) }
    }

    private func end() {
        guard var d = drag else { return }
        pacer.flush()
        if relative || d.value != item.value { sendNow() }
        if item.release == true { store.send(.faderRelease(surfaceID: surfaceID, itemID: item.id, total: relative ? d.total : nil)) }
        store.touchEnded()
        if relative { d.end(); withAnimation(.move.unless(still)) { drag = nil } } else {
            // Keep the value until the Mac sends it back, so the thumb doesn't jump.
            Task { try? await Task.sleep(for: .milliseconds(400)); if !touching { drag = nil } }
        }
    }
}

/// One finger sets two values.
struct PadControl: View {
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(RemoteStore.self) private var store
    @Environment(\.look) private var look
    let surfaceID: String
    let item: SurfaceSnapshot.LayoutItem
    @State private var held: CGPoint?
    @State private var active = false
    @State private var refusals = 0
    @State private var pacer = SendPacer()
    @GestureState private var touching = false

    private var point: CGPoint { held ?? CGPoint(x: item.value ?? 0.5, y: item.valueY ?? 0.5) }

    var body: some View {
        VStack(spacing: 6) {
            HStack {
                Text(item.label.isEmpty ? "XY pad" : item.label).fontWeight(.semibold)
                Spacer()
                Text("\(Int((point.x * 100).rounded())) · \(Int((point.y * 100).rounded()))").monospacedDigit().foregroundStyle(look.muted)
            }
            .sized(13, .medium).lineLimit(1).minimumScaleFactor(0.7)
            GeometryReader { g in
                RoundedRectangle(cornerRadius: look.radius).fill(look.well)
                    .overlay { Rectangle().fill(look.border).frame(width: 1) }.overlay { Rectangle().fill(look.border).frame(height: 1) }
                    .overlay {
                        Circle().fill(Color(hex: item.color) ?? look.accent).frame(width: 28, height: 28).scaleEffect(touching && !still ? 1.3 : 1).brightness(touching ? 0.1 : 0)
                            .position(x: point.x * g.size.width, y: (1 - point.y) * g.size.height)
                            .animation(.press, value: touching)
                    }
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 0).updating($touching) { _, on, _ in on = true }.onChanged { d in
                        guard active || store.isConnected else { return }
                        if !active { active = true; store.touchBegan() }
                        held = CGPoint(x: min(1, max(0, d.location.x / g.size.width)), y: min(1, max(0, 1 - d.location.y / g.size.height)))
                        pacer { sendNow() }
                    })
                    .onChange(of: touching) { was, now in
                        if now && !store.isConnected { refusals += 1; store.refuse() }
                        if was && !now { end() }
                    }
            }
        }
        .foregroundStyle(Color(hex: item.textColor) ?? look.text)
        .padding(8)
        .lit(RoundedRectangle(cornerRadius: look.cardCorner))
        .dims().modifier(Shake(count: refusals))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(item.label.isEmpty ? "XY pad" : item.label)
        .accessibilityValue("Across \(Int(point.x * 100))%, up \(Int(point.y * 100))%")
        .accessibilityAction(named: "Left") { nudge(-0.05, 0) }.accessibilityAction(named: "Right") { nudge(0.05, 0) }
        .accessibilityAction(named: "Up") { nudge(0, 0.05) }.accessibilityAction(named: "Down") { nudge(0, -0.05) }
    }

    private func nudge(_ x: Double, _ y: Double) {
        store.send(.xy(surfaceID: surfaceID, itemID: item.id, x: min(1, max(0, point.x + x)), y: min(1, max(0, point.y + y))))
    }
    private func sendNow() { if let held { store.send(.xy(surfaceID: surfaceID, itemID: item.id, x: held.x, y: held.y)) } }
    private func end() {
        guard active else { return }
        pacer.flush(); sendNow(); active = false; store.touchEnded()
        Task { try? await Task.sleep(for: .milliseconds(400)); if !touching { held = nil } }
    }
}

struct FieldControl: View {
    @Environment(RemoteStore.self) private var store
    @Environment(\.look) private var look
    let surfaceID: String
    let item: SurfaceSnapshot.LayoutItem
    @State private var text = ""
    @FocusState private var typing: Bool
    @State private var asks = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if !item.label.isEmpty { Text(item.label).sized(13).lineLimit(1).accessibilityHidden(true) }
            HStack(spacing: 6) {
                TextField("", text: $text, prompt: Text(example).foregroundStyle(look.muted.opacity(0.8)))
                    .focused($typing).sized(17, .regular)
                    .keyboardType(item.keyboard == "timecode" ? .numberPad : item.keyboard == "number" ? .numbersAndPunctuation : .default)
                    .autocorrectionDisabled().submitLabel(.go).onSubmit(go)
                    .padding(.horizontal, 10).frame(maxHeight: .infinity)
                    .background(look.well, in: RoundedRectangle(cornerRadius: look.radius))
                    .overlay { RoundedRectangle(cornerRadius: look.radius).strokeBorder(typing ? look.accent : .clear, lineWidth: 2) }
                    .animation(.fade, value: typing).modifier(Shake(count: asks))
                    .onChange(of: text) { _, now in let c = FieldText.clean(now, keyboard: item.keyboard); if c != now { text = c } }
                    .accessibilityLabel(item.label.isEmpty ? "Text" : item.label)
                Button(action: go) {
                    Text("Go").sized(17).padding(.horizontal, 14).frame(maxHeight: .infinity)
                        .foregroundStyle(look.onAccent).background(Color(hex: item.color) ?? look.accent, in: RoundedRectangle(cornerRadius: look.radius))
                        .ended(store.flashes[KeyID.surface(surfaceID, item.id)], size: 28).shakes(store.flashes[KeyID.surface(surfaceID, item.id)])
                }
                .buttonStyle(PressStyle()).accessibilityLabel("Go").accessibilityHint(item.label.isEmpty ? "Sends the text" : "Sends \(item.label)")
            }
        }
        .foregroundStyle(Color(hex: item.textColor) ?? look.text)
        .dims(store.flashes[KeyID.surface(surfaceID, item.id)])
    }

    /// What goes in the box, shown until something does.
    private var example: String { item.keyboard == "timecode" ? "00:00:00:00" : item.keyboard == "number" ? "123" : "" }

    private func go() {
        let t = text.trimmingCharacters(in: .whitespaces)
        store.tick()
        // Nothing to send yet: the box asks for it.
        guard !t.isEmpty else { typing = true; asks += 1; return }
        // Keep what was typed if it couldn't be sent.
        if store.send(.text(surfaceID: surfaceID, itemID: item.id, text: t), from: KeyID.surface(surfaceID, item.id)) { text = ""; typing = false }
    }
}

struct ListControl: View {
    @Environment(RemoteStore.self) private var store
    @Environment(\.look) private var look
    let surfaceID: String
    let item: SurfaceSnapshot.LayoutItem

    var body: some View {
        let rows = item.rows ?? []
        ScrollView {
            LazyVStack(spacing: 6) {
                if rows.isEmpty { Text(item.label.isEmpty ? "Nothing listed yet" : item.label).sized(13, .regular).foregroundStyle(look.muted).padding() }
                ForEach(rows.indices, id: \.self) { i in
                    let on = rows[i].selected == true, key = KeyID.row(surfaceID, item.id, i)
                    Button { store.tick(); store.send(.row(surfaceID: surfaceID, itemID: item.id, row: i), from: key) } label: {
                        HStack(spacing: 10) { KeyIcon(name: item.icon, tile: true, size: 26).ended((item.icon ?? "").isEmpty ? nil : store.flashes[key], size: 26); Text(rows[i].title).lineLimit(1); Spacer(minLength: 0) }
                            .sized(15).padding(.horizontal, 10).frame(minHeight: 44)
                            .foregroundStyle(on ? look.accent : Color(hex: item.textColor) ?? look.text)
                            // Where the Mac is now: amber, with a bar at its side.
                            .background(on ? look.accent.opacity(0.2) : .clear, in: RoundedRectangle(cornerRadius: look.radius))
                            .overlay(alignment: .leading) { if on { Capsule().fill(look.accent).frame(width: 4).padding(.vertical, 10) } }
                            .overlay(alignment: .trailing) { if (item.icon ?? "").isEmpty { Color.clear.frame(width: 24, height: 24).ended(store.flashes[key], size: 24).padding(.trailing, 10) } }
                            .lit(RoundedRectangle(cornerRadius: look.radius))
                            .dims(store.flashes[key]).shakes(store.flashes[key])
                            .animation(.fade, value: on)
                    }
                    .buttonStyle(PressStyle()).accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            .padding(6)
        }
        .background(Color(hex: item.color) ?? look.well, in: RoundedRectangle(cornerRadius: look.cardCorner))
    }
}

import SwiftUI
import Remote
import SurfaceWire

/// The deck or surface being used, with the tabs above it and the transport below.
struct ControlScreen: View {
    @Environment(RemoteStore.self) private var store
    @Environment(\.look) private var look
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.dynamicTypeSize) private var textSize
    @Binding var sheet: RootView.Sheet?

    private var macName: String { store.isDemo ? "Demo" : store.current?.name ?? "SonicFlow" }

    var body: some View {
        VStack(spacing: 12) {
            header
            if let s = store.remote.snapshot {
                TabStrip(snapshot: s)
                // Out of range, the last layout stays up, in gray. A key pressed then shakes and says why.
                ZStack { content(s) }
                    .animation(still ? .fade : .move, value: store.remote.selected)
                if s.transport && store.remote.surface == nil { TransportBar() }
            } else {
                waiting.frame(maxHeight: .infinity)
            }
        }
        .padding(.bottom, 8)
    }

    private var header: some View {
        HStack(spacing: 10) {
            if store.prefs.leftHanded { buttons; Spacer(); macMenu } else { macMenu; Spacer(); buttons }
        }
        .padding(.horizontal)
        .padding(.top, 8)
    }

    private var macMenu: some View {
        Menu {
            ForEach(store.macs) { m in
                Button { store.use(m) } label: {
                    if m.id == store.currentID && !store.isDemo { Label(m.name, systemImage: "checkmark") } else { Label(m.name, systemImage: "desktopcomputer") }
                }
            }
            Divider()
            Button("Pair another Mac…", systemImage: "plus") { sheet = .pair }
            if store.isDemo { Button("Leave the demo", systemImage: "xmark") { store.endDemo() } }
        } label: {
            HStack(spacing: 8) {
                ArtIcon(.laptop, size: 24)
                Text(macName).fontWeight(.semibold).lineLimit(textSize.isAccessibilitySize ? 2 : 1).minimumScaleFactor(0.7).multilineTextAlignment(.leading)
                Image(systemName: "chevron.down").font(.caption.bold()).foregroundStyle(look.muted)
                LinkMark(state: store.state)
            }
            // As in Apple's own bars, larger sizes show the name in the middle of the screen when it's held.
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            .padding(.leading, 12).padding(.trailing, 9).padding(.vertical, 4).frame(minHeight: 44)
            .lit(Capsule())
            .foregroundStyle(look.text)
        }
        .menuStyle(.button).buttonStyle(PressStyle())
        .accessibilityLabel("Mac: \(store.isDemo ? "Demo" : store.current?.name ?? "none")")
        .accessibilityValue(LinkMark.words(store.state))
        .accessibilityShowsLargeContentViewer { Label { Text(macName) } icon: { ArtIcon(.laptop, size: 60) } }
    }

    private var buttons: some View {
        HStack(spacing: 8) {
            RoundButton(art: .search, label: "Search commands") { sheet = .search }
            RoundButton(art: .gear, label: "Settings") { sheet = .settings }
        }
    }

    @ViewBuilder private func content(_ s: SurfaceSnapshot) -> some View {
        if let v = store.remote.surface { SurfaceScreen(view: v).id(v.id).transition(.arriving(still)) }
        else if let d = store.remote.deck { DeckGrid(deck: d).id(d.id).transition(.arriving(still)) }
        else {
            EmptyScreen(art: .decks, title: "No decks yet", text: "Make a deck on the Mac and it shows up here.")
                .frame(maxHeight: .infinity)
        }
    }

    @ViewBuilder private var waiting: some View {
        if store.state == .wrongCertificate {
            EmptyScreen(art: .lock, title: "This isn't the Mac you paired with",
                        text: "It holds a different key. That happens when SonicFlow on the Mac was set up again or replaced its certificate. If that was you, pair again.") {
                Button { sheet = .pair } label: { Label("Pair again", systemImage: "arrow.clockwise") }.buttonStyle(MainButtonStyle()).padding(.top, 8)
            }
        } else {
            EmptyScreen(art: .antenna, title: "Connecting to \(store.current?.name ?? "the Mac")…",
                        text: "Make sure SonicFlow is open on the Mac, and that both are on the same Wi-Fi.", waiting: true)
        }
    }
}

/// Connected, trying, or gone: three colors and three shapes. The arrows breathe while it tries, and hold still with Reduce Motion on.
struct LinkMark: View {
    @Environment(\.look) private var look
    @Environment(\.accessibilityReduceMotion) private var still
    let state: MacConnection.Status
    var body: some View {
        let trying = state == .connecting
        Image(systemName: trying ? "arrow.triangle.2.circlepath" : state == .connected ? "checkmark" : "xmark")
            .font(.system(size: 11, weight: .heavy)).foregroundStyle(look.well)
            .symbolEffect(.pulse, isActive: trying && !still)
            .frame(width: 22, height: 22).background(trying ? look.accent : state == .connected ? look.success : look.error, in: Circle())
            .animation(.fade, value: state)
            .accessibilityHidden(true)
    }

    static func words(_ state: MacConnection.Status) -> String {
        switch state { case .connected: "Connected"; case .connecting: "Connecting"; case .offline: "Offline"; case .wrongCertificate: "Holds a different key" }
    }
}

struct RoundButton: View {
    let art: Art, label: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            ArtIcon(art, size: 26).frame(width: 46, height: 46).lit(Circle())
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(label)
        .accessibilityShowsLargeContentViewer { Label { Text(label) } icon: { ArtIcon(art, size: 60) } }
    }
}

/// Every touch shows at once, before the Mac answers.
struct PressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var still
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .brightness(configuration.isPressed ? 0.18 : 0)
            .scaleEffect(configuration.isPressed && !still ? 0.92 : 1)
            .animation(.press, value: configuration.isPressed)
    }
}

/// Decks and surfaces as tabs, with the rest under More.
struct TabStrip: View {
    @Environment(RemoteStore.self) private var store
    @Environment(\.look) private var look
    @Environment(\.accessibilityReduceMotion) private var still
    @Namespace private var strip
    @ScaledMetric(relativeTo: .subheadline) private var tile = 22.0
    let snapshot: SurfaceSnapshot

    var body: some View {
        let split = DeckTabs.split(snapshot, store.prefs, selected: store.remote.selected)
        ScrollViewReader { scroll in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    if let deck = store.remote.deck, let parent = deck.parentID {
                        tab("Back", spoken: "Back to \(snapshot.decks.first { $0.id == parent }?.name ?? "the deck before")", on: false, back: true) { store.select(parent) }
                        tab(deck.name, on: true) { store.tick() }
                    } else {
                        ForEach(split.tabs) { t in
                            tab(t.name, surface: t.isSurface, on: t.id == store.remote.selected) { store.select(t.id) }.id(t.id)
                        }
                        if !split.more.isEmpty { more(split.more) }
                    }
                }
                .padding(.horizontal)
                .animation(.move.unless(still), value: store.remote.selected)
            }
            .onChange(of: store.remote.selected, initial: true) { _, id in withAnimation(.move.unless(still)) { scroll.scrollTo(id, anchor: .center) } }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    /// The open one is raised, and the block glides to the next one chosen. A blue tile is a surface, a gray one a deck.
    private func tab(_ name: String, spoken: String? = nil, surface: Bool = false, on: Bool, back: Bool = false, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 7) {
                if back { Image(systemName: "chevron.left").font(.footnote.bold()) }
                else { SymbolTile(symbol: surface ? "slider.vertical.3" : "square.grid.3x2.fill", hue: surface ? .blue : .slate, size: min(tile, 40)).opacity(on ? 1 : 0.75) }
                Text(name)
            }
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, 12).frame(minHeight: 44)
            .foregroundStyle(on ? look.text : look.muted)
            .background { if on { Color.clear.lit(RoundedRectangle(cornerRadius: look.radius), up: true).matchedGeometryEffect(id: "open", in: strip) } }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(spoken ?? name)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func more(_ tabs: [SurfaceTab]) -> some View {
        Menu {
            let groups = Dictionary(grouping: tabs) { $0.appName ?? "" }
            ForEach(groups.keys.sorted(), id: \.self) { app in
                Section(app) { ForEach(groups[app]!) { t in Button(t.name, systemImage: t.isSurface ? "slider.vertical.3" : "square.grid.3x2") { store.select(t.id) } } }
            }
        } label: {
            HStack(spacing: 6) { Text("More (\(tabs.count))"); Image(systemName: "chevron.down").font(.caption.bold()) }
                .font(.subheadline.weight(.semibold)).padding(.horizontal, 12).frame(minHeight: 44)
                .foregroundStyle(look.muted).contentShape(Rectangle())
        }
        .menuStyle(.button).buttonStyle(PressStyle())
        .accessibilityLabel("More decks, \(tabs.count)")
    }
}

struct TransportBar: View {
    @Environment(RemoteStore.self) private var store
    @Environment(\.look) private var look
    var body: some View {
        HStack(spacing: 8) {
            ForEach(RemoteRequest.Transport.allCases, id: \.self) { t in
                let key = KeyID.transport(t.rawValue)
                Button { store.tick(); store.send(.transport(t), from: key) } label: {
                    // The same tiles these symbols have on keys: green to play, red to stop or record.
                    SymbolTile(symbol: symbol(t), hue: t == .stop || t == .record ? .red : .green, size: 34).ended(store.flashes[key], size: 32)
                        .frame(maxWidth: .infinity, minHeight: 56)
                        .lit(RoundedRectangle(cornerRadius: look.cardCorner))
                        .dims(store.flashes[key]).shakes(store.flashes[key])
                }
                .buttonStyle(PressStyle())
                .accessibilityLabel(name(t))
                .accessibilityShowsLargeContentViewer { Label(name(t), systemImage: symbol(t)) }
            }
        }
        .accessibilityElement(children: .contain).accessibilityLabel("Transport")
        .padding(.horizontal)
        .frame(maxWidth: 640)
    }
    private func symbol(_ t: RemoteRequest.Transport) -> String {
        switch t { case .rtz: "backward.end.fill"; case .play: "play.fill"; case .stop: "stop.fill"; case .record: "record.circle.fill" }
    }
    private func name(_ t: RemoteRequest.Transport) -> String {
        switch t { case .rtz: "Return to start"; case .play: "Play"; case .stop: "Stop"; case .record: "Record" }
    }
}

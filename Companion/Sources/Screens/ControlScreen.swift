import SwiftUI
import Remote
import SurfaceWire

/// The deck or surface being used, with the tabs above it and the transport below.
struct ControlScreen: View {
    @Environment(RemoteStore.self) private var store
    @Environment(\.look) private var look
    @Binding var sheet: RootView.Sheet?

    var body: some View {
        VStack(spacing: 12) {
            header
            if let s = store.remote.snapshot {
                TabStrip(snapshot: s)
                content(s)
                    // Out of range, the last layout stays up with its keys off.
                    .disabled(!store.isConnected)
                    .opacity(store.isConnected ? 1 : 0.45)
                    .animation(.easeInOut(duration: 0.25), value: store.isConnected)
                if s.transport && store.remote.surface == nil { TransportBar().disabled(!store.isConnected).opacity(store.isConnected ? 1 : 0.45) }
            } else {
                Spacer()
                waiting
                Spacer()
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
                    if m.id == store.currentID && !store.isDemo { Label(m.name, systemImage: "checkmark") } else { Text(m.name) }
                }
            }
            Divider()
            Button("Pair another Mac…", systemImage: "plus") { sheet = .pair }
            if store.isDemo { Button("Leave the demo", systemImage: "xmark") { store.endDemo() } }
        } label: {
            HStack(spacing: 8) {
                Circle().fill(store.isConnected ? look.success : look.error).frame(width: 9, height: 9)
                Text(store.isDemo ? "Demo" : store.current?.name ?? "SonicFlow").fontWeight(.semibold).lineLimit(1)
                Image(systemName: "chevron.down").font(.caption.bold()).foregroundStyle(look.muted)
            }
            .padding(.horizontal, 14).frame(minHeight: 44)
            .background(look.surface, in: Capsule())
            .foregroundStyle(look.text)
        }
        .accessibilityLabel("Mac: \(store.current?.name ?? "Demo"), \(store.isConnected ? "connected" : "offline")")
    }

    private var buttons: some View {
        HStack(spacing: 8) {
            RoundButton(symbol: "magnifyingglass", label: "Search commands") { sheet = .search }
            RoundButton(symbol: "slider.horizontal.3", label: "Settings") { sheet = .settings }
        }
    }

    @ViewBuilder private func content(_ s: SurfaceSnapshot) -> some View {
        if let v = store.remote.surface { SurfaceScreen(view: v).id(v.id) }
        else if let d = store.remote.deck { DeckGrid(deck: d).id(d.id) }
        else {
            ContentUnavailableView("No decks yet", systemImage: "square.grid.3x3.fill", description: Text("Make a deck on the Mac and it shows up here."))
                .frame(maxHeight: .infinity)
        }
    }

    @ViewBuilder private var waiting: some View {
        if store.status == .wrongCertificate {
            VStack(spacing: 14) {
                Image(systemName: "lock.trianglebadge.exclamationmark.fill").font(.system(size: 44)).symbolRenderingMode(.multicolor)
                Text("This isn't the Mac you paired with").font(.title3.bold())
                Text("It holds a different key. That happens when SonicFlow on the Mac was set up again or replaced its certificate. If that was you, pair again.").foregroundStyle(look.muted)
                Button("Pair again") { sheet = .pair }.buttonStyle(MainButtonStyle())
            }
            .multilineTextAlignment(.center).padding(32).frame(maxWidth: 420)
        } else {
            VStack(spacing: 14) {
                ProgressView().controlSize(.large)
                Text("Connecting to \(store.current?.name ?? "the Mac")…").font(.title3.bold())
                Text("Make sure SonicFlow is open on the Mac, and that both are on the same Wi-Fi.").foregroundStyle(look.muted)
            }
            .multilineTextAlignment(.center).padding(32)
        }
    }
}

struct RoundButton: View {
    @Environment(\.look) private var look
    let symbol: String, label: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.body.weight(.semibold)).frame(width: 44, height: 44).background(look.surface, in: Circle()).foregroundStyle(look.text)
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(label)
    }
}

/// Every touch shows at once, before the Mac answers.
struct PressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var still
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .brightness(configuration.isPressed ? 0.18 : 0)
            .scaleEffect(configuration.isPressed && !still ? 0.95 : 1)
            .animation(configuration.isPressed ? .easeOut(duration: 0.05) : .spring(duration: 0.3, bounce: 0.4), value: configuration.isPressed)
    }
}

/// Decks and surfaces as tabs, with the rest under More.
struct TabStrip: View {
    @Environment(RemoteStore.self) private var store
    @Environment(\.look) private var look
    let snapshot: SurfaceSnapshot

    var body: some View {
        let split = DeckTabs.split(snapshot, store.prefs, selected: store.remote.selected)
        ScrollViewReader { scroll in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    if let deck = store.remote.deck, let parent = deck.parentID {
                        tab("Back", symbol: "chevron.left", on: false) { store.select(parent) }
                        tab(deck.name, on: true) {}
                    } else {
                        ForEach(split.tabs) { t in
                            tab(t.name, symbol: t.isSurface ? "slider.vertical.3" : nil, on: t.id == store.remote.selected) { store.select(t.id) }.id(t.id)
                        }
                        if !split.more.isEmpty { more(split.more) }
                    }
                }
                .padding(.horizontal)
            }
            .onChange(of: store.remote.selected, initial: true) { _, id in withAnimation { scroll.scrollTo(id, anchor: .center) } }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func tab(_ name: String, symbol: String? = nil, on: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) { if let symbol { Image(systemName: symbol).font(.footnote.bold()) }; Text(name) }
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 14).frame(minHeight: 44)
                .foregroundStyle(on ? look.accent : look.text)
                .background(look.surface, in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(on ? look.accent : .clear, lineWidth: 1.5))
        }
        .buttonStyle(PressStyle())
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func more(_ tabs: [SurfaceTab]) -> some View {
        Menu {
            let groups = Dictionary(grouping: tabs) { $0.appName ?? "" }
            ForEach(groups.keys.sorted(), id: \.self) { app in
                Section(app) { ForEach(groups[app]!) { t in Button(t.name) { store.select(t.id) } } }
            }
        } label: {
            Text("More (\(tabs.count))").font(.subheadline.weight(.semibold)).padding(.horizontal, 14).frame(minHeight: 44)
                .foregroundStyle(look.muted).background(look.surface, in: RoundedRectangle(cornerRadius: 10))
        }
    }
}

struct TransportBar: View {
    @Environment(RemoteStore.self) private var store
    @Environment(\.look) private var look
    var body: some View {
        HStack(spacing: 8) {
            ForEach(RemoteRequest.Transport.allCases, id: \.self) { t in
                Button { store.tick(); store.send(.transport(t)) } label: {
                    Image(systemName: symbol(t)).font(.title3).frame(maxWidth: .infinity, minHeight: 52)
                        .foregroundStyle(t == .record ? look.error : look.text)
                        .background(look.surface, in: RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(PressStyle())
                .accessibilityLabel(name(t))
            }
        }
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

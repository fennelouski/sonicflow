import SwiftUI
import Remote
import SurfaceWire

struct SearchScreen: View {
    @Environment(RemoteStore.self) private var store
    @Environment(\.look) private var look
    @Environment(\.dismiss) private var dismiss
    @FocusState private var typing: Bool

    var body: some View {
        @Bindable var store = store
        NavigationStack {
            List(store.remote.searchHits) { hit in
                let key = KeyID.command(hit.id)
                Button { store.run(hit) } label: {
                    HStack(spacing: 12) {
                        Group {
                            if let icon = hit.icon, hit.iconTile != nil { KeyIcon(name: icon, tile: true, size: 34, colors: hit.iconTile, drawing: hit.picture) }
                            else { SymbolTile(symbol: "list.bullet", hue: .slate, size: 34) }
                        }
                        .ended(store.flashes[key], size: 34)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(hit.title).fontWeight(.semibold).foregroundStyle(look.text)
                            if !hit.subtitle.isEmpty { Text(hit.subtitle).font(.footnote).foregroundStyle(look.muted) }
                        }
                        Spacer()
                        // It turns while the command runs. The mark on the icon then says how it ended.
                        ZStack {
                            if store.running.contains(key) { ProgressView().tint(look.onAccent).transition(.opacity) }
                            else { Image(systemName: "play.fill").font(.footnote.bold()).foregroundStyle(look.onAccent).transition(.opacity) }
                        }
                        .frame(width: 34, height: 34).background(look.accent, in: Circle())
                        .animation(.fade, value: store.running.contains(key))
                    }
                    .frame(minHeight: 44).contentShape(Rectangle())
                    .shakes(store.flashes[key])
                    .accessibilityElement(children: .combine)
                    .accessibilityValue(store.running.contains(key) ? "Running" : "")
                }
                .buttonStyle(PressStyle())
                .listRowBackground(look.surface)
                .accessibilityHint("Runs the command on the Mac")
            }
            .overlay {
                if store.query.isEmpty { EmptyScreen(art: .search, title: "Run any command", text: "Type part of its name. Letters can skip, so \"nvt\" finds New vocal track.") }
                else if store.remote.searchHits.isEmpty { EmptyScreen(art: .search, title: "No matches", text: "Try fewer letters.") }
            }
            .scrollContentBackground(.hidden).background(look.background)
            .searchable(text: $store.query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search commands")
            .autocorrectionDisabled().textInputAutocapitalization(.never)
            .navigationTitle("Search").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}

/// This device's own choices, and the Macs it knows.
struct SettingsScreen: View {
    @Environment(RemoteStore.self) private var store
    @Environment(\.look) private var look
    @Environment(\.dismiss) private var dismiss
    var pair: () -> Void
    @State private var forgetting: PairedMac?

    var body: some View {
        @Bindable var store = store
        NavigationStack {
            List {
                if let s = store.remote.snapshot {
                    Section {
                        ForEach(DeckTabs.all(s, store.prefs)) { t in
                            let hidden = store.prefs.hidden.contains(t.id)
                            HStack(spacing: 12) {
                                SymbolTile(symbol: t.isSurface ? "slider.vertical.3" : "square.grid.3x2.fill", hue: t.isSurface ? .blue : .slate).saturation(hidden ? 0 : 1).opacity(hidden ? 0.5 : 1)
                                VStack(alignment: .leading) {
                                    Text(t.name).foregroundStyle(hidden ? look.muted : look.text)
                                    Text(t.isSurface ? "Surface" : t.appName ?? "Any app").font(.footnote).foregroundStyle(look.muted)
                                }
                                .accessibilityElement(children: .combine).accessibilityValue(hidden ? "Hidden" : "")
                                Spacer()
                                Button { toggle(t.id) } label: {
                                    Image(systemName: hidden ? "eye.slash.fill" : "eye.fill").foregroundStyle(hidden ? look.muted : look.success).frame(width: 44, height: 44).contentShape(Rectangle())
                                        .contentTransition(.symbolEffect(.replace))
                                }
                                .buttonStyle(PressStyle())
                                .accessibilityLabel(hidden ? "Show \(t.name)" : "Hide \(t.name)")
                            }
                        }
                        .onMove { from, to in
                            var ids = DeckTabs.all(s, store.prefs).map(\.id)
                            ids.move(fromOffsets: from, toOffset: to)
                            store.prefs.order = ids
                        }
                    } header: { Text("Tabs on this device") } footer: { Text("Drag to reorder. Hidden ones stay under More. Other devices and the Mac don't change.").foregroundStyle(look.muted) }
                    .listRowBackground(look.surface)
                }
                Section("This device") {
                    Toggle(isOn: $store.prefs.haptics) { choice("Tap feedback", "hand.tap.fill", .purple) }
                    Toggle(isOn: $store.prefs.keepAwake) { choice("Keep the screen on", "sun.max.fill", .amber) }
                    Toggle(isOn: $store.prefs.leftHanded) { choice("Left-handed layout", "hand.point.left.fill", .teal) }
                }
                // Green is on, as everywhere.
                .tint(look.success)
                .onChange(of: store.prefs) { store.tick() }
                .listRowBackground(look.surface)
                Section {
                    ForEach(store.macs) { m in
                        HStack(spacing: 12) {
                            ArtIcon(.laptop, size: 28)
                            VStack(alignment: .leading) { Text(m.name); Text(m.address.display).font(.footnote).foregroundStyle(look.muted) }
                                .accessibilityElement(children: .combine)
                            Spacer()
                            Button { store.tick(); forgetting = m } label: { Text("Forget").fontWeight(.semibold).foregroundStyle(look.error).frame(minWidth: 44, minHeight: 44).contentShape(Rectangle()) }.buttonStyle(PressStyle()).accessibilityLabel("Forget \(m.name)")
                        }
                    }
                    Button(action: pair) { HStack(spacing: 12) { SymbolTile(symbol: "plus", hue: .slate); Text("Pair another Mac…").foregroundStyle(look.text) }
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle()) }.buttonStyle(PressStyle())
                } header: { Text("Macs") } footer: { Text("To cut a lost device off, use Revoke under Devices on the Mac.").foregroundStyle(look.muted) }
                .listRowBackground(look.surface)
            }
            .environment(\.editMode, .constant(.active))
            .scrollContentBackground(.hidden).background(look.background)
            .navigationTitle("Settings").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .confirmationDialog("Forget \(forgetting?.name ?? "")?", isPresented: Binding(get: { forgetting != nil }, set: { if !$0 { forgetting = nil } }), titleVisibility: .visible) {
                Button("Forget this Mac", role: .destructive) { if let m = forgetting { store.forget(m); store.tell("Forgot \(m.name)", .note) } }
            } message: { Text("You'll need a new pairing code to use it again.") }
        }
    }

    private func choice(_ name: String, _ symbol: String, _ hue: Hue) -> some View {
        HStack(spacing: 12) { SymbolTile(symbol: symbol, hue: hue); Text(name) }
    }

    private func toggle(_ id: String) {
        withAnimation(.move) { if store.prefs.hidden.remove(id) == nil { store.prefs.hidden.insert(id) } }
    }
}

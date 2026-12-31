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
                Button { store.tick(); if store.send(.run(commandID: hit.id)) { store.tell("Running \(hit.title)", failed: false) } } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(hit.title).fontWeight(.semibold).foregroundStyle(look.text)
                            if !hit.subtitle.isEmpty { Text(hit.subtitle).font(.footnote).foregroundStyle(look.muted) }
                        }
                        Spacer()
                        Image(systemName: "play.circle.fill").font(.title2).foregroundStyle(look.accent)
                    }
                }
                .listRowBackground(look.surface)
                .accessibilityHint("Runs the command on the Mac")
            }
            .overlay {
                if store.query.isEmpty { ContentUnavailableView("Run any command", systemImage: "magnifyingglass", description: Text("Type part of its name. Letters can skip, so \"nvt\" finds New vocal track.")) }
                else if store.remote.searchHits.isEmpty { ContentUnavailableView.search(text: store.query) }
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
                            HStack {
                                Button { toggle(t.id) } label: {
                                    Image(systemName: hidden ? "eye.slash.fill" : "eye.fill").foregroundStyle(hidden ? look.muted : look.accent).frame(width: 32, height: 32)
                                        .contentTransition(.symbolEffect(.replace))
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(hidden ? "Show \(t.name)" : "Hide \(t.name)")
                                VStack(alignment: .leading) {
                                    Text(t.name).foregroundStyle(hidden ? look.muted : look.text)
                                    Text(t.isSurface ? "Surface" : t.appName ?? "Any app").font(.footnote).foregroundStyle(look.muted)
                                }
                            }
                        }
                        .onMove { from, to in
                            var ids = DeckTabs.all(s, store.prefs).map(\.id)
                            ids.move(fromOffsets: from, toOffset: to)
                            store.prefs.order = ids
                            store.tick()
                        }
                    } header: { Text("Tabs on this device") } footer: { Text("Drag to reorder. Hidden ones stay under More. Other devices and the Mac don't change.") }
                    .listRowBackground(look.surface)
                }
                Section("This device") {
                    Toggle("Tap feedback", isOn: $store.prefs.haptics)
                    Toggle("Keep the screen on", isOn: $store.prefs.keepAwake)
                    Toggle("Left-handed layout", isOn: $store.prefs.leftHanded)
                }
                .listRowBackground(look.surface)
                Section {
                    ForEach(store.macs) { m in
                        HStack {
                            Image(systemName: "desktopcomputer").foregroundStyle(look.accent)
                            VStack(alignment: .leading) { Text(m.name); Text(m.address.display).font(.footnote).foregroundStyle(look.muted) }
                            Spacer()
                            Button("Forget", role: .destructive) { forgetting = m }.buttonStyle(.borderless)
                        }
                    }
                    Button("Pair another Mac…", systemImage: "plus", action: pair)
                } header: { Text("Macs") } footer: { Text("To cut a lost device off, use Revoke under Devices on the Mac.") }
                .listRowBackground(look.surface)
            }
            .environment(\.editMode, .constant(.active))
            .scrollContentBackground(.hidden).background(look.background)
            .navigationTitle("Settings").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .confirmationDialog("Forget \(forgetting?.name ?? "")?", isPresented: Binding(get: { forgetting != nil }, set: { if !$0 { forgetting = nil } }), titleVisibility: .visible) {
                Button("Forget this Mac", role: .destructive) { if let m = forgetting { store.forget(m) } }
            } message: { Text("You'll need a new pairing code to use it again.") }
        }
    }

    private func toggle(_ id: String) {
        store.tick()
        withAnimation(.move) { if store.prefs.hidden.remove(id) == nil { store.prefs.hidden.insert(id) } }
    }
}

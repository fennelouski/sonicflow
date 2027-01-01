import SwiftUI

@main
struct RemoteApp: App {
    @State private var store = RemoteStore()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .environment(\.look, store.look)
                .preferredColorScheme(.dark)
                .tint(store.look.accent)
                .task { store.start() }
                .onOpenURL { store.open($0) }
        }
        .onChange(of: phase) { _, now in
            // iOS suspends the app's connection in the background, so close it cleanly and open it again on return.
            switch now {
            case .active: store.resume()
            case .background: store.pause()
            default: break
            }
        }
    }
}

struct RootView: View {
    @Environment(RemoteStore.self) private var store
    @Environment(\.look) private var look
    @State private var sheet: Sheet?

    enum Sheet: String, Identifiable { case search, settings, pair; var id: String { rawValue } }

    var body: some View {
        ZStack {
            look.background.ignoresSafeArea()
            if store.current == nil && !store.isDemo { PairScreen().transition(.opacity) } else { ControlScreen(sheet: $sheet).transition(.opacity) }
        }
        .animation(.fade, value: store.current == nil && !store.isDemo)
        .foregroundStyle(look.text)
        .overlay(alignment: .bottom) { NoticeView() }
        .sheet(item: $sheet) { which in
            Group {
                switch which {
                case .search: SearchScreen()
                case .settings: SettingsScreen(pair: { sheet = .pair })
                case .pair:
                    NavigationStack {
                        PairScreen(done: { sheet = nil }).background(look.background).navigationBarTitleDisplayMode(.inline)
                            .toolbarBackground(look.background, for: .navigationBar).toolbarBackground(.visible, for: .navigationBar)
                            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { sheet = nil } } }
                    }
                }
            }
            .foregroundStyle(look.text)
            .background(look.background)
            .environment(store).environment(\.look, look)
            .tint(look.accent)
            .overlay(alignment: .bottom) { NoticeView() }
        }
        #if DEBUG
        .onAppear { sheet = RemoteStore.shown.flatMap(Sheet.init) }
        #endif
        .onChange(of: sheet) { _, now in store.isCovered = now != nil }
        .onChange(of: store.prefs.keepAwake && store.isConnected, initial: true) { _, on in UIApplication.shared.isIdleTimerDisabled = on }
    }
}

/// A short message at the bottom, such as why a command stopped.
struct NoticeView: View {
    @Environment(RemoteStore.self) private var store
    @Environment(\.look) private var look
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        ZStack {
            if let n = store.notice {
                HStack(spacing: 12) {
                    ToneMark(tone: n.tone)
                    Text(n.text).font(.subheadline).foregroundStyle(look.text).frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(14)
                .lit(RoundedRectangle(cornerRadius: look.cardCorner), up: true)
                .shadow(color: .black.opacity(0.4), radius: 12, y: 4)
                .padding()
                // Clear of the transport keys.
                .padding(.bottom, store.remote.snapshot?.transport == true && store.remote.surface == nil ? 68 : 0)
                .frame(maxWidth: 520)
                .onTapGesture { store.notice = nil }
                .accessibilityElement(children: .combine)
                .accessibilityHint("Double tap to dismiss")
                .accessibilityAction { store.notice = nil }
                .transition(still ? .opacity : .move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(still ? .fade : .move, value: store.notice)
    }
}

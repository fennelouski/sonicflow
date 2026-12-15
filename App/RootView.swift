import SwiftUI
import Engine

struct RootView: View {
    @Environment(AppModel.self) var model
    @Environment(\.colorScheme) var scheme
    @Environment(\.colorSchemeContrast) var contrast

    var body: some View {
        let palette = model.palette(darkAppearance: model.prefs.mode == .auto ? scheme == .dark : model.prefs.mode == .dark,
                                    increasedContrast: contrast == .increased)
        Group {
            if !model.prefs.onboarded {
                // Help links during setup open here, since the Help screen isn't shown until setup is done.
                OnboardingFlow()
                    .sheet(isPresented: Binding(get: { model.helpTopic != nil }, set: { if !$0 { model.helpTopic = nil } })) {
                        ArticleView(file: model.helpTopic ?? "") { model.helpTopic = nil }
                            .frame(minWidth: 640, minHeight: 560)
                            .environment(\.palette, palette)
                    }
            } else {
                switch model.prefs.design {
                case .studio: StudioShell()
                case .minimal: MinimalShell()
                case .touch: TouchShell()
                case .console: ConsoleShell()
                }
            }
        }
        .environment(\.palette, palette)
        .preferredColorScheme(model.prefs.mode == .auto ? nil : (model.prefs.mode == .dark ? .dark : .light))
        .background(palette.background)
        .tint(palette.accent)
        .overlay(alignment: .bottom) { ToastView() }
        .sheet(item: Binding(get: { model.pendingOpen.map(IdentifiedURL.init) }, set: { model.pendingOpen = $0?.url })) { item in
            ImportSheet(url: item.url).environment(\.palette, palette)
        }
    }
}

struct IdentifiedURL: Identifiable { let url: URL; var id: String { url.path } }

/// The design's sidebar: Library, Decks, Triggers; Studio; App.
struct Sidebar: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p

    var body: some View {
        @Bindable var model = model
        VStack(alignment: .leading, spacing: 2) {
            Text(AppInfo.displayName).font(p.ui(14, .bold)).foregroundStyle(p.text).padding(.horizontal, 12).padding(.top, 4).padding(.bottom, 12)
            item(.library); item(.packs); item(.decks); item(.surfaces); item(.triggers); item(.connections)
            // Team, Branding and Sync are for studios: until a team is joined, one Studio item leads to them.
            if model.library.teams.isEmpty {
                item(.team, title: "Studio")
            } else {
                MonoLabel("Studio").padding(.horizontal, 12).padding(.top, 14).padding(.bottom, 6)
                item(.team); item(.branding); item(.sync)
            }
            MonoLabel("App").padding(.horizontal, 12).padding(.top, 14).padding(.bottom, 6)
            item(.settings); item(.troubleshooting); item(.help)
            Spacer()
            if !model.running.isEmpty {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("\(model.running.count) running").font(p.ui(13)).foregroundStyle(p.muted)
                }.padding(12)
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 18)
        .frame(width: model.prefs.showSidebarLabels ? 200 : 64, alignment: .leading)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(p.sidebar)
        .overlay(alignment: .trailing) { Rectangle().fill(p.border).frame(width: 1) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Main")
    }

    func item(_ s: Screen, title: String? = nil) -> some View {
        let on = model.screen == s || (title != nil && [.branding, .sync].contains(model.screen))
        let name = title ?? s.title
        return Hover { hovering in
            Button { model.screen = s } label: {
                HStack {
                    if model.prefs.showSidebarLabels { Text(name) } else { Image(systemName: icon(s)).accessibilityLabel(name) }
                    Spacer(minLength: 0)
                    if s == .sync, case .conflict(let n) = model.syncStatus { Tag("\(n)", .accent) }
                    if s == .troubleshooting, model.runs.first?.status == .failed { Circle().fill(p.error).frame(width: 7, height: 7) }
                    if s == .packs, model.packUpdates > 0 { Tag("\(model.packUpdates)", .accent).accessibilityLabel("\(model.packUpdates) updates") }
                }
                .font(p.ui(14))
                .foregroundStyle(on || hovering ? p.text : p.muted)
                .padding(.horizontal, 12).padding(.vertical, 9)
                .background(on ? p.surface : .clear, in: RoundedRectangle(cornerRadius: 7))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(on ? .isSelected : [])
        }
    }

    func icon(_ s: Screen) -> String {
        switch s {
        case .library: return "list.bullet.rectangle"
        case .packs: return "shippingbox"
        case .decks: return "square.grid.3x3"
        case .surfaces: return "iphone.gen3"
        case .triggers: return "bolt"
        case .team: return "person.2"
        case .branding: return "paintpalette"
        case .sync: return "arrow.triangle.2.circlepath"
        case .connections: return "cable.connector"
        case .settings: return "gearshape"
        case .troubleshooting: return "stethoscope"
        case .help: return "questionmark.circle"
        }
    }
}

/// Console: sidebar plus one screen. Decks up front.
struct ConsoleShell: View {
    @Environment(AppModel.self) var model
    var body: some View {
        HStack(spacing: 0) {
            Sidebar()
            ScreenView(screen: model.screen)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

/// Minimal: the window is a search palette and nothing else. Everything else is one click away, and the menu bar item stays.
struct MinimalShell: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p
    @State private var full = false
    var body: some View {
        if full {
            VStack(spacing: 0) {
                HStack {
                    Spacer()
                    Button("Back to search") { full = false }.buttonStyle(.pbSmall)
                }.padding(8).background(p.sidebar)
                ConsoleShell()
            }
        } else {
            VStack(spacing: 0) {
                CommandPalette(close: {}).frame(maxWidth: 680).frame(maxHeight: .infinity)
                HStack(spacing: 16) {
                    ForEach([Screen.library, .decks, .triggers, .settings], id: \.self) { s in
                        LinkButton(s.title) { model.screen = s; full = true }
                    }
                    Spacer()
                    Muted("Cmd-K from here, Ctrl-Opt-Space from any app", size: 12)
                }
                .padding(.horizontal, 20).frame(minHeight: 44).background(p.sidebar)
            }
            .onChange(of: model.screen) { _, s in if s != .library { full = true } }
        }
    }
}

/// Touch: decks first, larger text and roomier controls, for a touchscreen or a Mac seen from across the room.
struct TouchShell: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p
    var body: some View {
        var big = p
        big.textScale = p.textScale * 1.3
        return ConsoleShell()
            .environment(\.palette, big)
            .onAppear { if model.screen == .library { model.screen = .decks } }
    }
}

/// Studio: three columns, built for editing commands. Library list, editor, run log.
struct StudioShell: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p
    var body: some View {
        HStack(spacing: 0) {
            Sidebar()
            if model.screen == .library {
                HSplitView {
                    LibraryList().frame(minWidth: 240, idealWidth: 280, maxWidth: 360)
                    CommandDetail().frame(minWidth: 420)
                    RunLogPanel().frame(minWidth: 260, idealWidth: 300, maxWidth: 400)
                }
            } else {
                ScreenView(screen: model.screen).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }
}

struct ScreenView: View {
    let screen: Screen
    var body: some View {
        switch screen {
        case .library: LibraryScreen()
        case .packs: PacksScreen()
        case .decks: DecksScreen()
        case .surfaces: SurfaceDesignerScreen()
        case .triggers: TriggersScreen()
        case .team: TeamScreen()
        case .branding: BrandingScreen()
        case .sync: SyncScreen()
        case .connections: ConnectionsScreen()
        case .settings: SettingsScreen()
        case .troubleshooting: TroubleshootingScreen()
        case .help: HelpScreen()
        }
    }
}

struct ToastView: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p
    var body: some View {
        if let t = model.toast {
            HStack(spacing: 12) {
                Text(t).font(p.ui(14)).foregroundStyle(p.text)
                Button("Dismiss") { model.toast = nil }.buttonStyle(.pbSmall)
            }
            .padding(12)
            .background(p.surface, in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(p.border))
            .padding(20)
            .task(id: t) {
                try? await Task.sleep(nanoseconds: 5_000_000_000)
                if model.toast == t { model.toast = nil }
            }
            .accessibilityAddTraits(.updatesFrequently)
        }
    }
}

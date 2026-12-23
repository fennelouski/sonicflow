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
        .overlay(alignment: .top) { CrashNotice() }
        .sheet(item: Binding(get: { model.pendingOpen.map(IdentifiedURL.init) }, set: { model.pendingOpen = $0?.url })) { item in
            ImportSheet(url: item.url).environment(\.palette, palette)
        }
    }
}

struct IdentifiedURL: Identifiable { let url: URL; var id: String { url.path } }

/// The sidebar: what you make, what plays it, who shares it, then the app itself at the foot.
struct Sidebar: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p
    @Environment(\.openWindow) var openWindow

    /// A narrow rail, its names in small type under the icons, for when the screen beside it needs the room.
    var rail = false

    var labels: Bool { model.prefs.showSidebarLabels && !rail }

    var body: some View {
        // Scrolls when the text size or a short window leaves too little room; otherwise the app's own screens sit at the foot.
        ViewThatFits(in: .vertical) {
            items()
            if rail { items(tight: true) }
            ScrollView { items(tight: rail) }.scrollIndicators(.never)
        }
        .frame(width: labels ? 200 * max(1, p.textScale) : rail ? 92 : p.controlHeight + 24)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(p.sidebar)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Main")
    }

    /// `tight` packs the rail closer, for a short window.
    func items(tight: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: tight ? 0 : 2) {
            item(.library); item(.packs)
            heading("Control")
            item(.decks); item(.surfaces); item(.triggers); item(.connections)
            heading("Share")
            // Team, Branding and Sync are for studios: until a team is joined, one Studio item leads to them.
            if model.library.teams.isEmpty {
                item(.team, title: "Studio")
            } else {
                item(.team); item(.branding); item(.sync)
            }
            Spacer(minLength: 16)
            item(.settings); item(.troubleshooting); item(.help)
            feedback
        }
        .padding(.horizontal, rail ? 4 : 10).padding(.top, 10).padding(.bottom, 8)
        .environment(\.itemHeight, tight ? 0 : p.controlHeight)
    }

    @ViewBuilder func heading(_ text: String) -> some View {
        if labels {
            GroupLabel(text).padding(.horizontal, 10).padding(.top, 14).padding(.bottom, 4)
        } else {
            Spacer().frame(height: rail ? 6 : 14)
        }
    }

    /// Opens its own window, so what you're giving feedback on stays in view.
    var feedback: some View {
        Hover { hovering in
            Button { model.gatherFeedback(); openWindow(id: FeedbackWindow.id) } label: {
                HStack(spacing: 10) {
                    Image(systemName: "exclamationmark.bubble").font(.system(size: 13, weight: .medium)).frame(width: 18)
                    if labels { Text("Send feedback").lineLimit(1); Spacer(minLength: 0) }
                }
                .modifier(RailName(name: rail ? "Feedback" : nil))
                .font(p.ui(13))
                .foregroundStyle(hovering ? p.text : p.muted)
                .padding(.horizontal, labels ? 10 : 0)
                .modifier(ItemHeight())
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(labels ? "" : "Send feedback")
            .accessibilityLabel("Send feedback")
        }
    }

    func item(_ s: Screen, title: String? = nil) -> some View {
        let on = model.screen == s || (title != nil && [.branding, .sync].contains(model.screen))
        let name = title ?? s.title
        return Hover { hovering in
            Button { model.screen = s } label: {
                HStack(spacing: 10) {
                    Image(systemName: icon(s)).font(.system(size: 13, weight: .medium))
                        .foregroundStyle(on ? p.accent : hovering ? p.text : p.muted)
                        .frame(width: 18)
                        .overlay(alignment: .topTrailing) {
                            // With labels off, a dot stands in for the count or the failed run.
                            if !labels, let color = badge(s)?.color { Lamp(color: color, size: 6).offset(x: 5, y: -4) }
                        }
                    if labels {
                        Text(name).lineLimit(1)
                        Spacer(minLength: 0)
                        if let badge = badge(s) {
                            if let count = badge.count { Tag("\(count)", .accent) } else { Lamp(color: badge.color) }
                        }
                    }
                }
                .modifier(RailName(name: rail ? name : nil))
                .font(p.ui(13, on ? .semibold : .regular))
                .foregroundStyle(on || hovering ? p.text : p.muted)
                .padding(.horizontal, labels ? 10 : 0)
                .modifier(ItemHeight())
                .background(on ? p.selected : .clear, in: RoundedRectangle(cornerRadius: 8))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(labels ? "" : name)
            .accessibilityLabel(badge(s).map { "\(name), \($0.says)" } ?? name)
            .accessibilityAddTraits(on ? .isSelected : [])
        }
    }

    /// What needs a look on a screen you're not on.
    func badge(_ s: Screen) -> (count: Int?, color: Color, says: String)? {
        if s == .sync, case .conflict(let n) = model.syncStatus { return (n, p.accent, "\(n) conflicts") }
        if s == .packs, model.packUpdates > 0 { return (model.packUpdates, p.accent, "\(model.packUpdates) updates") }
        if s == .troubleshooting, model.runs.first?.status == .failed { return (nil, p.error, "the last run failed") }
        return nil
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

private struct ItemHeightKey: EnvironmentKey { static let defaultValue: CGFloat = 32 }

private extension EnvironmentValues {
    var itemHeight: CGFloat {
        get { self[ItemHeightKey.self] }
        set { self[ItemHeightKey.self] = newValue }
    }
}

/// The least height of a sidebar item, which a short window's rail gives up.
private struct ItemHeight: ViewModifier {
    @Environment(\.itemHeight) var height
    func body(content: Content) -> some View { content.frame(maxWidth: .infinity, minHeight: height) }
}

/// The name under an icon in the sidebar's rail.
private struct RailName: ViewModifier {
    @Environment(\.palette) var p
    let name: String?
    func body(content: Content) -> some View {
        if let name {
            VStack(spacing: 2) {
                content
                Text(name).font(p.label(9.5)).lineLimit(1).minimumScaleFactor(0.7)
            }
            .padding(.vertical, 4)
        } else {
            content
        }
    }
}

/// The sidebar and a screen beside it, over the status bar. The sidebar becomes a rail in a window narrower than
/// `railBelow`; without one, in a window too narrow for its names, unless they're turned off already.
private struct Shell<Content: View>: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p
    var railBelow: CGFloat?
    @ViewBuilder var content: () -> Content
    var body: some View {
        GeometryReader { geo in
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    Sidebar(rail: railBelow.map { geo.size.width < $0 }
                            ?? (model.prefs.showSidebarLabels && geo.size.width < 1100 * max(1, p.textScale)))
                    // Held to the room there is, so a screen that needs more can't push the sidebar or status bar out of the window.
                    content()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .topLeading)
                        .clipped()
                }
                TransportBar()
            }
        }
    }
}

/// Console: sidebar plus one screen, over the status bar. Decks up front.
struct ConsoleShell: View {
    @Environment(AppModel.self) var model
    var railBelow: CGFloat?
    var body: some View {
        Shell(railBelow: railBelow) { ScreenView(screen: model.screen) }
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
        big.controlHeight = p.controlHeight * 1.1
        return ConsoleShell(railBelow: 1500)
            .environment(\.palette, big)
            .onAppear { if model.screen == .library, !ScreenTour.isOn { model.screen = .decks } }
    }
}

/// Studio: three columns, built for editing commands. Library list, editor, run log. A window too narrow for all three
/// leaves out the log, which the bar along the bottom still leads to.
struct StudioShell: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p
    var body: some View {
        Shell {
            if model.screen == .library {
                GeometryReader { geo in
                    HStack(spacing: 0) {
                        LibraryList().frame(width: min(300, max(240, geo.size.width * 0.24)))
                        Rectangle().fill(p.border).frame(width: 1)
                        CommandDetail().frame(maxWidth: .infinity, maxHeight: .infinity)
                        if geo.size.width >= 1150 * max(1, p.textScale) {
                            Rectangle().fill(p.border).frame(width: 1)
                            RunLogPanel().frame(width: 260)
                        }
                    }
                }
            } else {
                ScreenView(screen: model.screen)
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
                Text(t).font(p.ui(13)).foregroundStyle(p.text)
                Button("Dismiss") { model.toast = nil }.buttonStyle(.pbSmall)
            }
            .padding(.leading, 16).padding(.trailing, 8).padding(.vertical, 8)
            .floatingPanel(p, radius: 12)
            .shadow(color: .black.opacity(0.3), radius: 18, y: 8)
            .padding(.horizontal, 20).padding(.bottom, p.controlHeight + 24)
            .task(id: t) {
                try? await Task.sleep(nanoseconds: 5_000_000_000)
                if model.toast == t { model.toast = nil }
            }
            .accessibilityAddTraits(.updatesFrequently)
        }
    }
}

import SwiftUI
import AppKit
import Engine
import Sync
import Triggers

/// Gives compact windows, which live outside the main window, the current palette.
struct Themed<Content: View>: View {
    @Environment(AppModel.self) var model
    @ViewBuilder var content: Content
    var body: some View {
        let pal = model.currentPalette
        content.environment(\.palette, pal).preferredColorScheme(pal.isDark ? .dark : .light)
    }
}

extension AppModel {
    /// The keyboard shortcut assigned to a command, for display.
    func shortcut(for commandID: String) -> String? {
        for t in library.triggers where t.enabled && t.commandID == commandID {
            if case .hotkey(let k) = t.input { return k.display }
        }
        return nil
    }

    /// Commands run most recently, newest first, without repeats.
    func recentCommands(limit: Int) -> [Command] {
        var seen = Set<String>(), out: [Command] = []
        for r in runs where !r.dryRun && !seen.contains(r.commandID) {
            seen.insert(r.commandID)
            if let c = library.command(r.commandID) { out.append(c) }
            if out.count == limit { break }
        }
        if out.count < limit {
            for c in library.sortedCommands where c.favorite && !seen.contains(c.id) { out.append(c); if out.count == limit { break } }
        }
        return out
    }

    /// The deck for the front app, or the first top-level deck.
    var currentDeck: Deck? {
        let front = AppFamily.canonical(optional: NSWorkspace.shared.frontmostApplication?.bundleIdentifier)
        let top = library.sortedDecks.filter { $0.parentID == nil }
        return Deck.forContext(top, bundleID: front, windowTitle: Frontmost.context().windowTitle) ?? top.first { $0.app == front } ?? top.first { $0.app == prefs.daws.first.flatMap(AppNames.bundleID(forName:)) } ?? top.first
    }
}

// MARK: Menu bar popover

struct MenuBarPopover: View {
    @Environment(AppModel.self) var model
    var body: some View { Themed { MenuBarContent().showsReplies() } }
}

private struct MenuBarContent: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p
    @Environment(\.openWindow) var openWindow
    @State private var query = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if model.shortcutsPaused {
                HStack {
                    Image(systemName: "pause.rectangle").foregroundStyle(p.accent)
                    Text("Keyboard shortcuts are paused").font(p.ui(13)).foregroundStyle(p.text)
                    Spacer()
                    Button("Turn on") { model.toggleShortcutsPaused() }.buttonStyle(.pbSmall)
                }
            }
            if let why = model.attention {
                HStack {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(p.accent)
                    Text(why).font(p.ui(13)).foregroundStyle(p.text).fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    Button("Troubleshoot") { open(.troubleshooting) }.buttonStyle(.pbSmall)
                }
            }
            PBTextField("Search commands", text: $query, icon: "magnifyingglass")
            if query.isEmpty {
                let _ = model.libraryVersion
                if !model.library.pinnedListings.isEmpty {
                    GroupLabel("Pinned presets")
                    VStack(spacing: 0) { ForEach(model.library.pinnedListings.prefix(4), id: \.id) { c in commandRow(c) } }
                }
                GroupLabel("Recent")
                VStack(spacing: 0) {
                    ForEach(model.recentCommands(limit: 4), id: \.id) { c in commandRow(c) }
                    if model.recentCommands(limit: 1).isEmpty { Muted("Commands you run show up here.", size: 13).padding(.vertical, 6) }
                }
                if let deck = model.currentDeck {
                    GroupLabel("\(deck.name) deck").padding(.top, 2)
                    MiniDeck(deck: deck, columns: min(deck.columns, 4), limit: 8)
                }
            } else {
                VStack(spacing: 0) {
                    ForEach(model.library.search(query, limit: 8).filter { $0.kind == .command || $0.kind == .preset }) { r in
                        if let c = model.library.listing(r.id) { commandRow(c) }
                    }
                }
            }
            if !model.running.isEmpty {
                ForEach(model.running) { r in RunningRow(run: r) }
            }
            HStack(spacing: 2) {
                syncLabel
                Spacer()
                tool("Deck window", "square.grid.3x2") { openWindow(id: "deck-window"); NSApp.activate() }
                tool("Inspector", "scope") { openWindow(id: "inspector"); NSApp.activate() }
                tool("Send feedback", "exclamationmark.bubble") { model.gatherFeedback(); openWindow(id: FeedbackWindow.id); NSApp.activate() }
                tool("Settings", "gearshape") { open(.settings) }
                Button("Open \(AppInfo.displayName)") { open(.library) }.buttonStyle(.pbSmall).padding(.leading, 6)
            }
            .padding(.top, 2)
        }
        .padding(14)
        .frame(width: 340)
        .background(p.background)
    }

    func tool(_ title: String, _ symbol: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: symbol) }.buttonStyle(.pbQuiet).help(title).accessibilityLabel(title)
    }

    func commandRow(_ c: Command) -> some View {
        Hover { h in
            Button { model.run(c.id, trigger: "Menu bar") } label: {
                HStack(spacing: 10) {
                    IconTile(symbol: AppModel.symbol(for: c, in: model.commandSymbols), size: 24)
                    Text(c.name).font(p.ui(13.5)).foregroundStyle(p.text).lineLimit(1)
                    Spacer(minLength: 4)
                    if let s = model.shortcut(for: c.id) { KeyCap(s) }
                }
                .padding(.horizontal, 6).padding(.vertical, 5)
                .background(h ? p.selected : .clear, in: RoundedRectangle(cornerRadius: p.radius))
                .contentShape(Rectangle())
            }.buttonStyle(.pbPlain)
        }
    }

    var syncLabel: some View {
        let s = model.syncStatus
        let color: Color = {
            switch s { case .synced: return p.ok; case .error: return p.error; case .conflict: return p.accent; default: return p.muted }
        }()
        return HStack(spacing: 7) {
            Lamp(color: color)
            Text(model.conflicts.isEmpty ? s.label : SyncStatus.conflict(model.conflicts.count).label).font(p.ui(12)).foregroundStyle(p.muted)
        }
    }

    func open(_ screen: Screen) {
        model.screen = screen
        openWindow(id: "main")
        NSApp.activate()
    }
}

/// A small grid of deck keys that run on click.
struct MiniDeck: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p
    let deck: Deck
    var columns: Int
    var limit: Int

    var body: some View {
        let state = model.engine.state
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: columns), spacing: 6) {
            ForEach(Array(deck.buttons.sorted { $0.position < $1.position }.prefix(limit))) { b in
                let r = b.resolved(with: state)
                Button { press(b) } label: {
                    let lit = r.color != nil && r.color != b.color
                    let fill = r.color.map { Color(hex: $0) } ?? (p.isDark ? p.raised : p.surface)
                    VStack(spacing: 3) {
                        if let icon = r.icon { KeyIcon(name: icon, base: model.library.root, tile: r.color == nil, size: 20) }
                        Text(r.label).font(p.label(12)).lineLimit(1).minimumScaleFactor(0.8)
                    }
                        .foregroundStyle(r.textColor.map { Color(hex: $0) } ?? p.text)
                        .padding(.horizontal, 4)
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .background(KeyCapFill(color: r.color.map { Color(hex: $0) }, icon: r.icon, radius: p.radius))
                        .overlay(RoundedRectangle(cornerRadius: p.radius).strokeBorder(p.hairline))
                        .shadow(color: lit ? fill.opacity(0.5) : .clear, radius: lit ? 7 : 0)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.pbPlain)
                // Only keys that run a command do anything here.
                .disabled(b.commandID == nil)
            }
        }
        .padding(8)
        .background(p.well, in: RoundedRectangle(cornerRadius: p.cardCorner))
        .overlay(RoundedRectangle(cornerRadius: p.cardCorner).strokeBorder(p.hairline))
    }

    func press(_ b: DeckButton) {
        if let c = b.commandID { model.run(c, trigger: "Deck \(deck.name)") }
    }
}

// MARK: Command palette

struct CommandPalette: View {
    @Environment(AppModel.self) var model
    var close: () -> Void
    var body: some View { Themed { PaletteContent(close: close) } }
}

private struct PaletteContent: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p
    var close: () -> Void
    @State private var query = ""
    @State private var index = 0
    @State private var focused = false

    var results: [Command] {
        if query.isEmpty { return model.recentCommands(limit: 8) + model.library.sortedCommands.filter { c in !model.recentCommands(limit: 8).contains { $0.id == c.id } }.prefix(8) }
        let front = AppFamily.canonical(optional: NSWorkspace.shared.frontmostApplication?.bundleIdentifier)
        // Commands for the front app rank first among equal matches.
        return model.library.search(query, limit: 30).filter { $0.kind == .command || $0.kind == .preset }
            .compactMap { model.library.listing($0.id) }
            .enumerated().sorted { a, b in
                let fa = a.element.app == front, fb = b.element.app == front
                return fa != fb ? fa : a.offset < b.offset
            }.map(\.element)
    }

    var body: some View {
        let list = Array(results.prefix(12))
        let symbols = model.commandSymbols
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").font(.system(size: 16, weight: .medium)).foregroundStyle(p.accent)
                ThemedField("Run a command", text: $query, size: 18, focused: $focused, onSubmit: { runSelected(list) }, onKey: { key in
                    switch key {
                    case #selector(NSResponder.moveDown(_:)): index = min(index + 1, max(list.count - 1, 0))
                    case #selector(NSResponder.moveUp(_:)): index = max(index - 1, 0)
                    case #selector(NSResponder.cancelOperation(_:)): close()
                    default: return false
                    }
                    return true
                })
                    .onChange(of: query) { index = 0 }
            }
            .padding(.horizontal, 20).frame(height: 58)
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 2) {
                        ForEach(Array(list.enumerated()), id: \.element.id) { i, c in
                            Button { index = i; runSelected(list) } label: {
                                HStack(spacing: 12) {
                                    IconTile(symbol: AppModel.symbol(for: c, in: symbols))
                                    Text(c.name).font(p.ui(14, i == index ? .semibold : .regular)).foregroundStyle(p.text).lineLimit(1)
                                    Spacer(minLength: 8)
                                    Text(sourceLabel(c)).font(p.ui(12)).foregroundStyle(p.muted).lineLimit(1)
                                    if let key = model.library.triggers(for: c.id).lazy.compactMap({ t -> KeyChord? in if case .hotkey(let k) = t.input { return k }; return nil }).first {
                                        KeyCap(key.display)
                                    }
                                }
                                .padding(.horizontal, 12).padding(.vertical, 7)
                                .background(i == index ? p.selected : .clear, in: RoundedRectangle(cornerRadius: p.cardCorner))
                                .contentShape(Rectangle())
                            }.buttonStyle(.pbPlain).id(i)
                        }
                        if list.isEmpty { Muted("No command matches.", size: 13).padding(16) }
                    }.padding(.horizontal, 8).padding(.bottom, 8)
                }
                .onChange(of: index) { proxy.scrollTo(index) }
            }
            HStack(spacing: 16) {
                hint("Return", "Run"); hint("↑ ↓", "Choose"); hint("Esc", "Close")
                Spacer()
            }
            .padding(.horizontal, 20).frame(height: 40)
            .background(p.sidebar)
        }
        .clipShape(RoundedRectangle(cornerRadius: p.cardCorner))
        .floatingPanel(p)
        .onAppear { query = ""; index = 0; focused = true }
        .onKeyPress(.downArrow) { index = min(index + 1, max(list.count - 1, 0)); return .handled }
        .onKeyPress(.upArrow) { index = max(index - 1, 0); return .handled }
        .onKeyPress(.escape) { close(); return .handled }
    }

    func hint(_ key: String, _ what: String) -> some View {
        HStack(spacing: 6) { KeyCap(key); Text(what).font(p.ui(12)).foregroundStyle(p.muted) }
            .accessibilityElement(children: .combine)
    }

    func sourceLabel(_ c: Command) -> String {
        if let item = model.library.commands[c.id], case .team = item.layer { return "Team" }
        return c.app.map(AppNames.display) ?? ""
    }

    func runSelected(_ list: [Command]) {
        guard list.indices.contains(index) else { return }
        let c = list[index]
        close()
        // Give focus back to the app the person was in before the command starts sending keys.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { model.run(c.id, trigger: "Palette") }
    }
}

// MARK: Floating strip

struct FloatingStrip: View {
    var body: some View { Themed { StripContent() } }
}

private struct StripContent: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p

    var commands: [Command] {
        let picked = model.prefs.stripCommands.compactMap(model.library.listing)
        if !picked.isEmpty { return picked }
        let front = model.prefs.daws.first.flatMap(AppNames.bundleID(forName:))
        return Array(model.library.sortedCommands.filter { $0.favorite || $0.app == front }.prefix(4))
    }

    var body: some View {
        let symbols = model.commandSymbols
        HStack(spacing: 6) {
            ForEach(commands.prefix(5), id: \.id) { c in
                Button { model.run(c.id, trigger: "Floating strip") } label: {
                    HStack(spacing: 7) {
                        IconTile(symbol: AppModel.symbol(for: c, in: symbols), size: 22)
                        Text(shortName(c)).font(p.label(13)).lineLimit(1)
                    }.frame(minHeight: 38)
                }.buttonStyle(.pb).help(c.name)
            }
            Menu {
                ForEach(model.library.sortedCommands.prefix(30), id: \.id) { c in
                    Button(c.name) { model.run(c.id, trigger: "Floating strip") }
                }
                Divider()
                Button("Hide strip") { model.prefs.showFloatingStrip = false }
            } label: { Image(systemName: "ellipsis").frame(minHeight: 38) }
            .pbMenu(.pbQuiet).accessibilityLabel("More commands")
        }
        .padding(7)
        .floatingPanel(p)
    }

    func shortName(_ c: Command) -> String {
        c.name.count <= 12 ? c.name : String(c.name.split(separator: " ").first ?? Substring(c.name))
    }
}

// MARK: Running indicator

struct RunningIndicator: View {
    var body: some View { Themed { IndicatorContent() } }
}

private struct IndicatorContent: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p

    var body: some View {
        VStack(spacing: 6) {
            if model.running.isEmpty, let failed = model.recentFailure {
                FailureRow(run: failed)
            } else if model.running.isEmpty, let finished = model.recentFinish {
                FinishedRow(run: finished)
            } else if model.running.isEmpty, let reply = model.reply, reply.away {
                HStack(spacing: 10) {
                    ReplyMark(reply: reply)
                    Text(reply.text).font(p.ui(14, .semibold)).foregroundStyle(p.text).lineLimit(2)
                    Spacer(minLength: 0)
                }
            } else {
                ForEach(model.running.prefix(2)) { r in RunningRow(run: r) }
            }
        }
        .padding(12)
        .floatingPanel(p, edge: model.running.isEmpty && model.recentFailure != nil ? p.error : nil)
    }
}

/// "Print stems. Finished in 240 ms", with the ring closed.
struct FinishedRow: View {
    @Environment(\.palette) var p
    let run: RunRecord

    var body: some View {
        HStack(spacing: 10) {
            ZStack {
                Circle().stroke(RunMark.color(run.status, p), lineWidth: 4)
                RunMark(status: run.status)
            }
            .padding(2).frame(width: 32, height: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text(run.commandName).font(p.ui(14, .semibold)).foregroundStyle(p.text).lineLimit(1)
                Text(run.status == .passed ? "\(run.headline) in \(TransportBar.time(run.durationMs))" : run.headline)
                    .font(p.ui(12)).foregroundStyle(p.muted).lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }
}

/// "Print stems failed. It couldn't find the Bounce window. Run again · Show log"
struct FailureRow: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p
    let run: RunRecord

    var body: some View {
        HStack(spacing: 10) {
            IconTile(symbol: "xmark", size: 32, color: p.error)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(run.commandName) failed").font(p.ui(14, .semibold)).foregroundStyle(p.text).lineLimit(1)
                Text(run.headline).font(p.ui(12)).foregroundStyle(p.muted).lineLimit(2)
            }
            Spacer()
            Button("Run again") { model.recentFailure = nil; model.run(run.commandID, trigger: "Run again") }.buttonStyle(.pbSmall)
            Button("Show log") {
                model.recentFailure = nil
                model.screen = .troubleshooting
                NSApp.activate()
            }.buttonStyle(.pbSmall)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(run.commandName) failed. \(run.headline)")
    }
}

/// "Batch bounce. Step 7 of 12. Bouncing Mix v3 Instrumental. Stop"
struct RunningRow: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p
    let run: RunRecord

    var body: some View {
        let current = run.steps.last { $0.status == .running } ?? run.steps.last
        let done = run.steps.filter { $0.status != .running && $0.status != .pending }.count
        HStack(spacing: 10) {
            ProgressRing(value: Double(done) / Double(max(run.totalSteps, 1)))
            VStack(alignment: .leading, spacing: 2) {
                Text(run.commandName).font(p.ui(14, .semibold)).foregroundStyle(p.text).lineLimit(1)
                Text("Step \(run.totalSteps == 0 ? "\(max(done, 1))" : "\(min(done + 1, run.totalSteps)) of \(run.totalSteps)").\(current.map { " \($0.summary)." } ?? "")")
                    .font(p.ui(12)).foregroundStyle(p.muted).lineLimit(1)
            }
            Spacer()
            Button("Stop") { model.engine.cancel(runID: run.id) }.buttonStyle(.pbSmall)
        }
    }
}

/// How far a run has got, as a ring that lights around.
struct ProgressRing: View {
    @Environment(\.palette) var p
    var value: Double
    var body: some View {
        ZStack {
            Circle().stroke(p.raised, lineWidth: 4)
            Circle().trim(from: 0, to: CGFloat(min(max(value, 0.03), 1))).stroke(p.accent, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .padding(2).frame(width: 32, height: 32)
        .accessibilityHidden(true)
    }
}

import SwiftUI
import AppKit
import Engine

@main
struct SonicFlowApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate

    /// Before any window is made, since macOS reads the choice once.
    init() { ScrollBars.setUp() }

    var body: some Scene {
        Window(AppInfo.displayName, id: "main") {
            RootView()
                .environment(delegate.model)
                .frame(minWidth: 900, minHeight: 640)
        }
        .windowStyle(.hiddenTitleBar)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("New Command") { _ = delegate.model.newCommand(); delegate.model.screen = .library }.keyboardShortcut("n")
                Button("New Script") { _ = delegate.model.newCommand(kind: .script(source: "")); delegate.model.screen = .library }.keyboardShortcut("n", modifiers: [.command, .shift])
            }
            CommandGroup(after: .help) {
                SendFeedbackMenuItem(model: delegate.model)
                Button("Editor Tour") { delegate.model.startEditorTour() }
            }
            CommandGroup(after: .windowArrangement) {
                Button("Show Next Command Tab") { delegate.model.switchEditorTab(by: 1) }.keyboardShortcut("]", modifiers: [.command, .shift])
                Button("Show Previous Command Tab") { delegate.model.switchEditorTab(by: -1) }.keyboardShortcut("[", modifiers: [.command, .shift])
            }
            CommandGroup(replacing: .appSettings) {
                GoButton(model: delegate.model, screen: .settings, title: "Settings…", key: ",")
            }
            CommandGroup(after: .textEditing) {
                GoButton(model: delegate.model, screen: .library, title: "Find Command", key: "f", modifiers: [.command, .option], focusSearch: true)
            }
            CommandMenu("Go") {
                ForEach(Array(Screen.goOrder.enumerated()), id: \.element) { i, screen in
                    GoButton(model: delegate.model, screen: screen, title: screen.title, key: i < 9 ? KeyEquivalent(Character("\(i + 1)")) : nil)
                }
            }
            CommandMenu("Run") {
                Button("Command Palette") { delegate.showPalette() }.keyboardShortcut("k")
                Button("Stop Everything") { delegate.model.panic() }.keyboardShortcut(".", modifiers: [.command, .option, .control])
                PauseShortcutsButton(model: delegate.model)
                Divider()
                OpenDeckWindowButton()
                OpenInspectorButton()
            }
        }

        Window("Decks", id: "deck-window") {
            Themed { DeckWindow().showsReplies() }
                .environment(delegate.model)
        }
        .defaultSize(width: 420, height: 760)

        Window("UI Inspector", id: "inspector") {
            Themed { InspectorWindow().showsReplies() }
                .environment(delegate.model)
        }
        .windowResizability(.contentSize)
        .defaultPosition(.topTrailing)

        Window("Send Feedback", id: FeedbackWindow.id) {
            Themed { FeedbackWindow().showsReplies() }
                .environment(delegate.model)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 820, height: 700)

        MenuBarExtra {
            MenuBarPopover()
                .environment(delegate.model)
        } label: {
            Image(systemName: !delegate.model.running.isEmpty ? "play.square.fill" : delegate.model.shortcutsPaused ? "pause.rectangle"
                  : delegate.model.attention != nil ? "exclamationmark.triangle.fill" : "square.grid.3x3.fill")
                .accessibilityLabel(delegate.model.attention.map { "\(AppInfo.displayName): \($0)" } ?? AppInfo.displayName)
        }
        .menuBarExtraStyle(.window)
    }
}

/// Run > UI Inspector. Shows what's under the pointer and how a command would find it.
/// Run > Pause Keyboard Shortcuts. Shows the key set in Settings; the menu shortcut itself is fixed.
struct PauseShortcutsButton: View {
    var model: AppModel
    var body: some View {
        Button(model.shortcutsPaused ? "Turn Keyboard Shortcuts Back On" : "Pause Keyboard Shortcuts") { model.toggleShortcutsPaused() }
    }
}

struct OpenDeckWindowButton: View {
    @Environment(\.openWindow) var openWindow
    var body: some View {
        Button("Deck Window") { openWindow(id: "deck-window") }.keyboardShortcut("d", modifiers: [.command, .option])
    }
}

/// Shows a screen in the main window, opening the window if it was closed.
struct GoButton: View {
    @Environment(\.openWindow) var openWindow
    let model: AppModel
    let screen: Screen
    let title: String
    var key: KeyEquivalent?
    var modifiers: EventModifiers = .command
    var focusSearch = false
    var body: some View {
        let button = Button(title) {
            model.screen = screen
            if focusSearch { model.librarySearchRequest += 1 }
            openWindow(id: "main")
        }
        if let key { button.keyboardShortcut(key, modifiers: modifiers) } else { button }
    }
}

struct OpenInspectorButton: View {
    @Environment(\.openWindow) var openWindow
    var body: some View {
        Button("UI Inspector") { openWindow(id: "inspector") }.keyboardShortcut("i", modifiers: [.command, .option])
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = AppModel()
    private var palette: FloatingPanel?
    private var strip: FloatingPanel?
    private var indicator: FloatingPanel?
    private var observers: [NSObjectProtocol] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        if ScreenTour.isOn {
            Fonts.registerBundled(extra: [])
            Task { await ScreenTour.run(model) }
            return
        }
        Fonts.registerBundled(extra: [BrandKits.folder(model).appendingPathComponent("fonts")])
        model.applyBrandKit()
        model.start()
        observers.append(NotificationCenter.default.addObserver(forName: .showPalette, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.showPalette() }
        })
        updateStrip()
        observeRunning()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationWillTerminate(_ notification: Notification) { model.sessionLog.end() }

    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls { OpenFiles.open(url, model: model) }
    }

    // MARK: Command palette

    func showPalette() {
        if palette == nil {
            palette = FloatingPanel(size: NSSize(width: 560, height: 380), level: .modalPanel, closesOnResign: true) {
                CommandPalette(close: { [weak self] in self?.palette?.close() }).environment(self.model)
            }
        }
        palette?.showCentered()
    }

    // MARK: Floating strip

    func updateStrip() {
        if model.prefs.showFloatingStrip {
            if strip == nil {
                strip = FloatingPanel(size: NSSize(width: 520, height: 64), level: .floating, closesOnResign: false) {
                    FloatingStrip().environment(self.model)
                }
            }
            strip?.showAtBottom()
        } else {
            strip?.close()
        }
    }

    // MARK: Running indicator

    private func observeRunning() {
        withObservationTracking {
            _ = model.running
            _ = model.recentFailure
            _ = model.recentFinish
            _ = model.reply
            _ = model.prefs.showFloatingStrip
        } onChange: { [weak self] in
            Task { @MainActor in
                guard let self else { return }
                self.updateIndicator()
                self.updateStrip()
                self.observeRunning()
            }
        }
    }

    private func updateIndicator() {
        if model.running.isEmpty && model.recentFailure == nil && model.recentFinish == nil && model.reply?.away != true {
            indicator?.close()
            return
        }
        if indicator == nil {
            indicator = FloatingPanel(size: NSSize(width: 420, height: 72), level: .floating, closesOnResign: false) {
                RunningIndicator().environment(self.model)
            }
            indicator?.animationBehavior = .utilityWindow
        }
        indicator?.showTopRight()
    }
}

/// A borderless panel that floats over other apps without taking focus from the DAW, except the palette.
final class FloatingPanel: NSPanel {
    private let closesOnResign: Bool

    init<Content: View>(size: NSSize, level: NSWindow.Level, closesOnResign: Bool, @ViewBuilder content: () -> Content) {
        self.closesOnResign = closesOnResign
        super.init(contentRect: NSRect(origin: .zero, size: size),
                   styleMask: closesOnResign ? [.titled, .fullSizeContentView] : [.nonactivatingPanel, .titled, .fullSizeContentView],
                   backing: .buffered, defer: false)
        self.level = level
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        isMovableByWindowBackground = true
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        backgroundColor = .clear
        standardWindowButton(.closeButton)?.isHidden = true
        standardWindowButton(.miniaturizeButton)?.isHidden = true
        standardWindowButton(.zoomButton)?.isHidden = true
        contentView = NSHostingView(rootView: content())
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { closesOnResign }

    override func resignKey() {
        super.resignKey()
        if closesOnResign { close() }
    }

    override func cancelOperation(_ sender: Any?) { if closesOnResign { close() } }

    func showCentered() {
        if let screen = NSScreen.main {
            let f = screen.visibleFrame
            setFrameOrigin(NSPoint(x: f.midX - frame.width / 2, y: f.midY + f.height * 0.12))
        }
        NSApp.activate()
        makeKeyAndOrderFront(nil)
    }

    func showAtBottom() {
        if let f = NSScreen.main?.visibleFrame, !isVisible { setFrameOrigin(NSPoint(x: f.midX - frame.width / 2, y: f.minY + 24)) }
        orderFrontRegardless()
    }

    func showTopRight() {
        if let f = NSScreen.main?.visibleFrame { setFrameOrigin(NSPoint(x: f.maxX - frame.width - 16, y: f.maxY - frame.height - 16)) }
        orderFrontRegardless()
    }
}

/// Files opened from Finder: packs, themes, invites, command files.
enum OpenFiles {
    static func open(_ url: URL, model: AppModel) {
        model.pendingOpen = url
        model.screen = {
            switch url.pathExtension.lowercased() {
            case "sonicflowinvite": return .team
            case "json" where url.path.contains("theme"): return .settings
            default: return .library
            }
        }()
    }
}

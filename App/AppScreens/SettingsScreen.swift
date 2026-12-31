import SwiftUI
import AppKit
import UniformTypeIdentifiers
import Engine
import Actions
import Themes
import Triggers

struct SettingsScreen: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p
    @State private var tab: Tab = .appearance

    enum Tab: String, CaseIterable { case appearance = "Appearance", devices = "Devices", permissions = "Permissions", shortcuts = "Shortcuts", updates = "Updates", privacy = "Privacy"
        var art: Art {
            switch self {
            case .appearance: return .palette
            case .devices: return .keys
            case .permissions: return .key
            case .shortcuts: return .keyboard
            case .updates: return .outbox
            case .privacy: return .lock
            }
        }
    }

    func tabs(icons: Bool) -> some View {
        ForEach(Tab.allCases, id: \.self) { t in
            let on = tab == t
            Hover { hovering in
                Button { tab = t } label: {
                    HStack(spacing: 7) { if icons { ArtIcon(t.art, size: 18) }; Text(t.rawValue).lineLimit(1).fixedSize() }
                        .font(p.ui(13, on ? .semibold : .regular)).foregroundStyle(on || hovering ? p.text : p.muted)
                        .padding(.horizontal, 12).frame(minHeight: p.controlHeight)
                        .selectedBlock(on, hovering: hovering)
                        .contentShape(Rectangle())
                }.buttonStyle(.pbPlain)
            }
            .accessibilityAddTraits(on ? .isSelected : [])
        }
    }

    var body: some View {
        Page(eyebrow: nil, title: "Settings", art: .gear, subtitle: Screen.settings.purpose) {
            // Without icons where they'd push the last tab onto a row alone.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 4) { tabs(icons: true) }
                HStack(spacing: 2) { tabs(icons: false) }
                FlowRows(spacing: 4) { tabs(icons: true) }
            }
            switch tab {
            case .appearance: AppearanceSettings()
            case .devices: DeviceSettings()
            case .permissions: PermissionSettings()
            case .shortcuts: ShortcutSettings()
            case .updates: UpdateSettings()
            case .privacy: PrivacySettings()
            }
            HStack(spacing: 8) {
                Tag("Locked")
                Muted("Managed by your team. Your admin can lock settings from the brand kit. Locked rows show this tag and can't be changed here.", size: 13)
            }
        }
    }
}

struct AppearanceSettings: View {
    private static let accents = ["#F2A93B", "#4FD1B5", "#7FB2FF", "#FF9B8C", "#C9A2FF"]
    private static let accentNames = ["#F2A93B": "Amber", "#4FD1B5": "Teal", "#7FB2FF": "Blue", "#FF9B8C": "Coral", "#C9A2FF": "Violet"]
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p
    @Environment(\.openWindow) var openWindow

    var body: some View {
        @Bindable var model = model
        let themeLocked = model.isLocked("appearance.theme")
        HStack(alignment: .top, spacing: 16) {
            Card {
                setting("Design") { ChoiceRow(options: Design.allCases, selection: $model.prefs.design) { $0.title } }
                Muted(model.prefs.design.summary, size: 13)
                setting("Mode") { ChoiceRow(options: Theme.Mode.allCases, selection: $model.prefs.mode) { $0.rawValue.capitalized } }
                if model.prefs.mode != .dark, !model.theme.hasLight {
                    Muted("\(model.theme.name) has only dark colors. Pick another theme for a light window.", size: 13)
                }
                setting("Accent") {
                    FlowRows {
                        ForEach(Self.accents, id: \.self) { hex in
                            Button { model.prefs.accent = hex; model.did("Accent changed") } label: {
                                Circle().fill(Color(hex: hex)).frame(width: 26, height: 26)
                                    .overlay(Circle().strokeBorder(p.text, lineWidth: (model.prefs.accent ?? model.theme.dark.accent).uppercased() == hex ? 2 : 0))
                            }.buttonStyle(.pbPlain).accessibilityLabel("\(Self.accentNames[hex] ?? hex) accent")
                                .accessibilityAddTraits((model.prefs.accent ?? model.theme.dark.accent).uppercased() == hex ? .isSelected : [])
                        }
                        ColorDot("Custom accent", color: Binding(get: { Color(hex: model.prefs.accent ?? model.theme.dark.accent) },
                                                                 set: { model.prefs.accent = $0.hexString }),
                                 isOpen: Self.accents.contains((model.prefs.accent ?? model.theme.dark.accent).uppercased()))
                        Text("Custom").font(p.ui(13)).foregroundStyle(p.muted)
                        if model.prefs.accent != nil { LinkButton("Theme's own") { model.prefs.accent = nil; model.did("Back to the theme's accent", .undone) } }
                    }
                }
                setting("Density") { ChoiceRow(options: Theme.Density.allCases, selection: $model.prefs.density) { $0.rawValue.capitalized } }
                setting("Text size") {
                    HStack {
                        Text("A").font(p.ui(12)).foregroundStyle(p.muted)
                        PBSlider("Text size", value: $model.prefs.textScale, in: 0.85...1.75, step: 0.05).frame(width: 220)
                        Text("A").font(p.ui(20)).foregroundStyle(p.muted)
                        Text("\(Int((model.prefs.textScale * 100).rounded()))%").font(p.ui(12)).foregroundStyle(p.muted).monospacedDigit()
                    }
                }
                setting("Button shape") { ChoiceRow(options: Theme.ButtonShape.allCases, selection: $model.prefs.buttonShape) { $0.rawValue.capitalized } }
            }
            .disabled(themeLocked)
            VStack(spacing: 16) {
                Card {
                    HStack { SectionTitle("Themes", art: .palette); if themeLocked { Tag("Locked") } }
                    ForEach(model.workspace.themes.themes) { t in
                        Button { model.prefs.themeID = t.id } label: {
                            HStack {
                                // Its light side unless it's a dark theme in a dark window, outlined so a color like the card's still shows.
                                let c = t.mode == .dark && p.isDark ? t.dark : t.light ?? t.dark
                                HStack(spacing: 0) {
                                    ForEach(Array([c.background, c.surface, t.dark.accent, c.text].enumerated()), id: \.offset) { _, hex in
                                        Rectangle().fill(Color(hex: hex)).frame(width: 15, height: 18)
                                    }
                                }
                                .clipShape(RoundedRectangle(cornerRadius: p.smallCorner))
                                .overlay(RoundedRectangle(cornerRadius: p.smallCorner).strokeBorder(p.controlBorder))
                                Text(t.name).font(p.ui(14)).foregroundStyle(p.text).lineLimit(1).minimumScaleFactor(0.8)
                                Spacer(minLength: 4)
                                if model.prefs.themeID == t.id { Tag("Current theme", .ok).fixedSize() }
                            }.padding(.vertical, 4).contentShape(Rectangle())
                        }.buttonStyle(.pbPlain).disabled(themeLocked)
                    }
                    FlowRows {
                        Button("Import theme") { importTheme() }.buttonStyle(.pbSmall).disabled(themeLocked)
                        Button("Export theme") { exportTheme() }.buttonStyle(.pbSmall)
                        Button("Reset section") { reset() }.buttonStyle(.pbSmall).disabled(themeLocked)
                    }
                    Muted("A theme is one JSON file. Share it on its own or inside a pack.", size: 13)
                }
                Card {
                    SectionTitle("Layout", art: .tools)
                    CheckRow("Show sidebar labels", isOn: $model.prefs.showSidebarLabels)
                    CheckRow("Switch decks when I change apps", isOn: $model.prefs.switchDecksWithApp)
                    CheckRow("Click sounds on surfaces", isOn: $model.prefs.clickSounds)
                    CheckRow("Show the floating strip above the DAW", isOn: $model.prefs.showFloatingStrip)
                    LinkButton("Preview the compact layouts") { NotificationCenter.default.post(name: .showPalette, object: nil) }
                }
            }
        }
    }

    func setting<C: View>(_ title: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 6) { FieldLabel(title); content() }
    }

    func importTheme() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let t = try model.workspace.themes.importTheme(from: url)
            model.prefs.themeID = t.id
            let warnings = Contrast.check(t)
            if warnings.isEmpty { model.did("Imported \(t.name)", .added) }
            else { model.toast = "Imported \(t.name). \(warnings.count) color pair\(warnings.count == 1 ? "" : "s") fall below AA contrast." }
        } catch { model.toast = "Couldn't import: \(error.localizedDescription)" }
    }

    func exportTheme() {
        var t = model.theme
        t.mode = model.prefs.mode; t.density = model.prefs.density; t.buttons.shape = model.prefs.buttonShape
        if let a = model.prefs.accent { t.setAccent(a) }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "\(t.id).json"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try model.workspace.themes.export(t, to: url); model.did("Exported \(t.name)") } catch { model.toast = "Couldn't export: \(error.localizedDescription)" }
    }

    func reset() {
        model.prefs.accent = nil
        model.prefs.mode = model.theme.mode
        model.prefs.density = model.theme.density
        model.prefs.buttonShape = model.theme.buttons.shape
        model.prefs.textScale = 1
        model.did("Back to the theme's own look", .undone)
    }
}

struct DeviceSettings: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p
    @State private var newKey = ""
    @State private var newValue = ""

    var body: some View {
        @Bindable var model = model
        HStack(alignment: .top, spacing: 16) {
            Card {
                SectionTitle("This Mac", art: .laptop)
                FieldLabel("Room name")
                PBTextField("Room A", text: $model.prefs.roomName).named("Room name")
                Muted("Shown on paired phones, and available to commands as {{room}}.", size: 13)
                FieldLabel("Variables")
                ForEach(model.prefs.machineVariables.keys.sorted(), id: \.self) { k in
                    HStack {
                        Text(k).font(p.mono(13)).foregroundStyle(p.text).frame(width: 140, alignment: .leading)
                        TextField("", text: Binding(get: { model.prefs.machineVariables[k] ?? "" }, set: { model.prefs.machineVariables[k] = $0 }))
                            .textFieldStyle(.roundedBorder).font(p.mono(13))
                        Button { model.prefs.machineVariables.removeValue(forKey: k); model.did("Removed \(k)", .removed) } label: { Image(systemName: "minus.circle") }
                            .buttonStyle(.pbPlain).foregroundStyle(p.muted).accessibilityLabel("Remove \(k)")
                    }
                }
                HStack {
                    TextField("bounceFolder", text: $newKey).textFieldStyle(.roundedBorder).font(p.mono(13)).frame(width: 140)
                    TextField("/Volumes/Mixes", text: $newValue).textFieldStyle(.roundedBorder).font(p.mono(13))
                    Button("Add") { model.prefs.machineVariables[newKey] = newValue; model.did("Added \(newKey)", .added); newKey = ""; newValue = "" }
                        .buttonStyle(.pbSmall).disabled(newKey.isEmpty)
                }
                Muted("Paths and names that differ per Mac. Commands read them as {{name}}.", size: 13)
            }
            Card {
                SectionTitle("Stream Deck", art: .decks)
                ElgatoNotice()
                if model.streamDecks.isEmpty { Muted("No Stream Deck connected.", size: 13) }
                ForEach(model.streamDecks) { d in StreamDeckRow(device: d) }
                Muted("Names, brightness and the deck each one starts on are kept for this Mac.", size: 13)
                SectionTitle("Phones and tablets", art: .phone)
                FieldLabel("Port")
                TextField("8443", value: $model.prefs.surfacePort, format: .number.grouping(.never)).textFieldStyle(.roundedBorder).frame(width: 100)
                CheckRow("Share decks with paired phones", isOn: $model.prefs.surfaceServerOn)
                if let url = model.surfaceURL { Text(url).font(p.mono(13)).foregroundStyle(p.accent).textSelection(.enabled) }
                Muted("Only devices on this network can connect, and only after pairing.", size: 13)
            }
        }
    }
}

struct PermissionSettings: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p

    var body: some View {
        let _ = model.permissionsTick
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Permission.allCases) { perm in
                Row {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack { Text(perm.title).font(p.ui(14, .semibold)).foregroundStyle(p.text); if perm.required { Tag("Required") } }
                        Muted(perm.reason, size: 13)
                    }
                    Spacer()
                    if perm == .automation {
                        Button("Open settings") { perm.openSettings() }.buttonStyle(.pbSmall)
                    } else if perm.isGranted {
                        Tag("Allowed", .ok)
                    } else {
                        Button("Allow") { model.ask(for: perm); DispatchQueue.main.asyncAfter(deadline: .now() + 1) { model.permissionsTick += 1 } }.buttonStyle(.pbSmall)
                    }
                }
            }
            HStack {
                Button("Check again") { model.tryShortcutsAgain() }.buttonStyle(.pbSmall)
                Muted("macOS asks once. If you said no, turn it on in System Settings, Privacy & Security.", size: 13)
            }.padding(.top, 12)
        }
    }
}

struct ShortcutSettings: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p

    var body: some View {
        @Bindable var model = model
        Card { OpenAtLoginRow() }
        Card {
            shortcut("Open the command palette", "Search and run any command from any app.", $model.prefs.paletteHotkey)
            shortcut("Panic key", "Stops every running command and releases held keys and mouse buttons.", $model.prefs.panicKey)
            shortcut("Pause keyboard shortcuts", "Lets keys reach the front app, for typing names. Press again to turn them back on. MIDI and Stream Deck keep working.", $model.prefs.pauseShortcutsKey)
            Rectangle().fill(p.border).frame(height: 1)
            SectionTitle("Phone transport")
            Muted("Keys sent to the front app when a phone's transport buttons are pressed. A command called transport.play, transport.stop, transport.rtz or transport.record takes over that button.", size: 13)
            ForEach(["play", "stop", "rtz", "record"], id: \.self) { k in
                HStack {
                    Text(k == "rtz" ? "Return to zero" : k.capitalized).font(p.ui(14)).foregroundStyle(p.text).frame(width: 140, alignment: .leading)
                    KeyRecorder(value: Binding(get: { model.workspace.transportKeys[k] ?? "" }, set: { model.workspace.transportKeys[k] = $0; saveTransport() }))
                }
            }
        }
        .onAppear(perform: loadTransport)
    }

    func shortcut(_ title: String, _ detail: String, _ value: Binding<String>) -> some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(p.ui(14, .semibold)).foregroundStyle(p.text)
                Muted(detail, size: 13)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 4) {
                KeyRecorder(value: value).frame(width: 220)
                ForEach(ConflictChecker.globalKeyWarnings(value.wrappedValue), id: \.self) { w in
                    Text(w).font(p.ui(12)).foregroundStyle(p.accent).frame(width: 220, alignment: .trailing).multilineTextAlignment(.trailing)
                }
            }
        }
    }

    func saveTransport() { UserDefaults.standard.set(model.workspace.transportKeys, forKey: "transportKeys"); model.did("Key saved") }
    func loadTransport() {
        if let saved = UserDefaults.standard.dictionary(forKey: "transportKeys") as? [String: String] { model.workspace.transportKeys = saved }
    }
}

struct UpdateSettings: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p

    var body: some View {
        VStack(spacing: 16) {
            Card {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(AppInfo.displayName) \(AppInfo.version)").font(p.ui(15, .semibold)).foregroundStyle(p.text)
                        Muted("Open source. Updates come from the project's releases page.", size: 13)
                    }
                    Spacer()
                }
            }
            Card {
                SectionTitle("Updated your DAW?", art: .search)
                Muted("Test every command in dry mode and get a list of the ones that need attention.", size: 13)
                Button("Run update check") { model.screen = .troubleshooting; NotificationCenter.default.post(name: .runUpdateCheck, object: nil) }.buttonStyle(.pbPrimary)
            }
        }
    }
}

struct PrivacySettings: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p

    var body: some View {
        VStack(spacing: 16) {
            Card {
                SectionTitle("Nothing leaves this Mac", art: .lock)
                Muted("No account, no analytics, and no crash report is ever sent by itself. Commands, run logs and screenshots stay in your library folder. Feedback goes only when you press Send, and you can read all of it first. Team libraries sync only through the folder or repository you chose.", size: 14)
                HStack {
                    Button("Show library folder") { NSWorkspace.shared.activateFileViewerSelecting([model.library.root]) }.buttonStyle(.pb)
                    Button("Show run logs") { NSWorkspace.shared.open(model.library.logsURL) }.buttonStyle(.pb)
                    Button("Clear run log") { clearLog() }.buttonStyle(.pb)
                }
                Muted("Failure screenshots are only taken when Screen Recording is allowed, and are kept with the run log.", size: 13)
            }
            Card {
                SectionTitle("AI coding agents", art: .robot)
                Muted("An agent such as Claude Code or Cursor can list, read, write, check and dry-run your commands through SonicFlow's MCP server. It can't press keys or click in your apps, and each save keeps the version before it in History. What the agent reads goes wherever that agent sends it, usually its own company's servers. Add it in Claude Code with:", size: 13)
                Text(Self.agentSetupLine).font(p.mono(12)).foregroundStyle(p.text).textSelection(.enabled)
                    .padding(10).frame(maxWidth: .infinity, alignment: .leading)
                    .background(p.background, in: RoundedRectangle(cornerRadius: p.radius))
                HStack {
                    Button("Copy") {
                        model.copy(Self.agentSetupLine, saying: "Copied. Paste it in Terminal.")
                    }.buttonStyle(.pb)
                    Muted("Other agents take the same command in their MCP settings. Add --read-only to leave out writing.", size: 12)
                }
            }
        }
    }

    /// The tool sits beside the app's own executable, wherever the app is.
    static var agentSetupLine: String {
        let cli = (Bundle.main.executableURL?.deletingLastPathComponent() ?? URL(fileURLWithPath: "/Applications/SonicFlow.app/Contents/MacOS"))
            .appendingPathComponent("sonicflow-cli").path
        let quoted = cli.contains(" ") ? "'\(cli)'" : cli
        return "claude mcp add sonicflow -- \(quoted) mcp"
    }

    func clearLog() {
        let alert = NSAlert()
        alert.messageText = "Clear the run log?"
        alert.informativeText = "Removes every past run, failure screenshot and session log from this Mac."
        alert.addButton(withTitle: "Clear"); alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        try? FileManager.default.removeItem(at: model.workspace.runLog.currentURL)
        try? FileManager.default.removeItem(at: model.workspace.runLog.screenshotsURL)
        model.sessionLog.clear()
        model.runs = []
        model.did("Cleared the run log", .removed)
    }
}

extension Notification.Name {
    static let runUpdateCheck = Notification.Name("runUpdateCheck")
}

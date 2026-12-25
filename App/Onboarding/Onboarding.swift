import Combine
import SwiftUI
import AppKit
import Engine
import Core
import Actions
import Sync
import Themes

/// Welcome → Permissions → Setup → Tour. A deck on the left lights up as each step is done.
struct OnboardingFlow: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p
    @State private var step = 1

    var body: some View {
        HStack(spacing: 0) {
            OnboardingFaceplate(step: step)
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    switch step {
                    case 1: WelcomeStep(next: { step = 2 })
                    case 2: PermissionsStep(back: { step = 1 }, next: { step = 3 })
                    case 3: SetupStep(back: { step = 2 }, next: { step = 4 })
                    default: TourStep(done: { model.prefs.onboarded = true })
                    }
                }
                .frame(maxWidth: 680, alignment: .leading)
                .padding(.horizontal, 40).padding(.top, 28).padding(.bottom, 40)
                .frame(maxWidth: .infinity)
            }
        }
        .background(p.background)
    }
}

/// The left side of setup: a deck whose keys light as you go, over the list of steps.
struct OnboardingFaceplate: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p
    let step: Int

    static let steps = ["Welcome", "Permissions", "Your studio", "First command"]
    static let keys = ["record.circle", "play.fill", "stop.fill", "scissors", "waveform", "square.and.arrow.down", "speaker.slash", "slider.horizontal.3", "tray.and.arrow.up"]

    var body: some View {
        VStack(alignment: .leading, spacing: 32) {
            deck
            VStack(alignment: .leading, spacing: 14) {
                ForEach(1...Self.steps.count, id: \.self) { n in
                    HStack(spacing: 12) {
                        Lamp(color: n < step ? p.ok : n == step ? p.accent : nil, size: 8)
                        Text(Self.steps[n - 1]).font(p.ui(14, n == step ? .semibold : .regular)).foregroundStyle(n == step ? p.text : p.muted)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("\(Self.steps[n - 1]), step \(n) of \(Self.steps.count)\(n < step ? ", done" : "")")
                    .accessibilityAddTraits(n == step ? .isSelected : [])
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 32).padding(.top, 40).padding(.bottom, 24)
        .frame(width: 292)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(p.sidebar)
    }

    var deck: some View {
        // Two keys light per step, and all of them by the last.
        let lit = step >= 4 ? 9 : step * 2
        let p = model.hardwarePalette(self.p)
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
            ForEach(Array(Self.keys.enumerated()), id: \.offset) { i, symbol in
                let on = i < lit
                Image(systemName: symbol).font(.system(size: 20, weight: .medium)).foregroundStyle(on ? p.onAccent : p.muted)
                    .frame(maxWidth: .infinity, maxHeight: .infinity).aspectRatio(1, contentMode: .fit)
                    .background(on ? p.accent : p.raised, in: RoundedRectangle(cornerRadius: 12))
                    .shadow(color: on ? p.accent.opacity(0.4) : .clear, radius: on ? 9 : 0)
            }
        }
        .padding(16)
        .background(p.well, in: RoundedRectangle(cornerRadius: 24))
        .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(p.hairline))
        .accessibilityHidden(true)
    }
}

struct StepHeader: View {
    @Environment(\.palette) var p
    let step: Int
    let title: String
    let lead: String?
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(p.ui(26, .semibold)).foregroundStyle(p.text).accessibilityAddTraits(.isHeader)
                .accessibilityLabel("\(title). Step \(step) of \(OnboardingFaceplate.steps.count)")
            if let lead { Muted(lead, size: 15) }
        }
    }
}

// MARK: Step 1

struct WelcomeStep: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p
    let next: () -> Void
    @State private var name = NSFullUserName()
    @State private var invite = ""
    @State private var inviteError: String?
    @State private var showJoin = false

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            StepHeader(step: 1, title: "Welcome to \(AppInfo.displayName)",
                       lead: "Macros, decks and control surfaces for your DAW and every other Mac app. Free, and yours to keep.")
            HStack(spacing: 8) { Tag("No account"); Tag("No password"); Tag("Works offline") }
            InstallLocationCard()
            Card {
                SectionTitle("Set up this Mac", art: .laptop)
                VStack(alignment: .leading, spacing: 6) {
                    Text("Your name (optional)").font(p.ui(14, .semibold)).foregroundStyle(p.text)
                    PBTextField("Your name", text: $name)
                    Muted("Shown next to changes you make in a shared library. It never leaves your Mac unless you join a team.", size: 13)
                }
                HStack(spacing: 12) {
                    Button("Start") { model.prefs.userName = name.trimmingCharacters(in: .whitespaces); next() }.buttonStyle(.pbPrimary)
                    Spacer()
                    if !showJoin { LinkButton("Joining a studio's shared library?") { showJoin = true } }
                }
                // Most people start alone, so the invite is one click away rather than on the first screen.
                if showJoin {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Join a team").font(p.ui(14, .semibold)).foregroundStyle(p.text)
                        HStack {
                            PBTextField("Paste an invite code", text: $invite, mono: true)
                            Button("Join") { join() }.buttonStyle(.pb).disabled(invite.isEmpty)
                            Button("Open invite file") { openInvite() }.buttonStyle(.pb)
                        }
                        if let inviteError { Text(inviteError).font(p.ui(13)).foregroundStyle(p.error) }
                        Muted("You can also join later from the Team screen.", size: 13)
                    }
                }
            }
            HStack(spacing: 4) {
                Muted("Moving from another automation tool?")
                LinkButton("See the migration guide") { model.openHelp("migration") }
            }
        }
    }

    func join() {
        do {
            let i = try TeamInvite(code: invite.trimmingCharacters(in: .whitespacesAndNewlines))
            try Teams.join(i, model: model)
            model.prefs.userName = name
            next()
        } catch {
            inviteError = "That invite code isn't valid. Ask for a new one, or open the invite file."
        }
    }

    func openInvite() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = []
        panel.allowsOtherFileTypes = true
        panel.message = "Choose the .\(TeamInvite.fileExtension) file you were sent."
        guard panel.runModal() == .OK, let url = panel.url, let text = try? String(contentsOf: url, encoding: .utf8) else { return }
        invite = text.trimmingCharacters(in: .whitespacesAndNewlines)
        join()
    }
}

// MARK: Step 2

struct PermissionsStep: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p
    let back: () -> Void
    let next: () -> Void
    @State private var tick = 0
    @State private var warned = false
    let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            StepHeader(step: 2, title: "Give \(AppInfo.displayName) permission to work",
                       lead: "macOS asks before any app can control another. Only Accessibility is needed now. Input Monitoring is needed for keyboard shortcuts; the rest are asked for when you first use the feature.")
            Card(padding: 4) {
                VStack(spacing: 0) {
                    PermissionRow(title: "Accessibility", detail: "Lets commands click buttons, open menus and read controls in your DAW.",
                                  permission: .accessibility, first: true, tick: tick)
                    PermissionRow(title: "Automation", detail: "Asked once per app, the first time a command targets it.", permission: .automation, tick: tick)
                    PermissionRow(title: "Input Monitoring", detail: "Optional. Lets keyboard shortcuts run commands from any app.",
                                  permission: .inputMonitoring, tick: tick)
                    PermissionRow(title: "Screen Recording", detail: "Optional. Saves a screenshot when a step fails, and finds controls by how they look in plugins that expose nothing else.",
                                  permission: .screenRecording, tick: tick)
                    PermissionRow(title: "Local network", detail: "Optional. Lets phones, tablets and other Macs on your Wi-Fi connect.", permission: nil, tick: tick)
                }
                .padding(.horizontal, 12)
            }
            StopKeysCard().id(tick)
            Muted("\(AppInfo.displayName) collects no data and makes no network calls unless you turn on sync, open Packs, or a command of yours does.", size: 13)
            if warned && !Permission.accessibility.isGranted {
                Text("Without Accessibility, commands can't click menus or buttons, so most of them will fail. You can turn it on later from Troubleshooting.")
                    .font(p.ui(13)).foregroundStyle(p.error).fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Button("Back", action: back).buttonStyle(.pb)
                Spacer()
                Button(warned && !Permission.accessibility.isGranted ? "Continue without it" : "Continue") {
                    if Permission.accessibility.isGranted || warned { next() } else { warned = true }
                }.buttonStyle(.pbPrimary)
            }
        }
        .onReceive(timer) { _ in tick += 1 }
    }
}

/// The two keys to know before anything runs: they work from any app once Input Monitoring is on.
struct StopKeysCard: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p

    var body: some View {
        let stop = KeyChord(parsing: model.prefs.panicKey)?.display ?? "Ctrl Opt Cmd ."
        let pause = KeyChord(parsing: model.prefs.pauseShortcutsKey)?.display ?? "Ctrl Opt Cmd /"
        Card {
            VStack(alignment: .leading, spacing: 8) {
                GroupLabel("If a command goes wrong")
                keyLine(stop, "stops every running command and lets go of any held keys.")
                keyLine(pause, "pauses keyboard shortcuts, so keys reach your DAW while you type a name. Press it again to turn them back on.")
                Muted(Permission.inputMonitoring.isGranted
                      ? "Both work from any app."
                      : "From any app once Input Monitoring is on. Until then, stop a command from the menu bar icon, where running commands show with Stop.",
                      size: 13)
            }
        }
    }

    func keyLine(_ key: String, _ what: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            KeyCap(key)
            Text(what).font(p.ui(13)).foregroundStyle(p.text).fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct PermissionRow: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p
    let title: String
    let detail: String
    let permission: Permission?
    var first = false
    let tick: Int

    var body: some View {
        Row(divider: !first) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(p.ui(14, .semibold)).foregroundStyle(p.text)
                Muted(detail, size: 13)
            }
            Spacer()
            status
        }
        .id(tick)
    }

    @ViewBuilder var status: some View {
        switch permission {
        case .accessibility?:
            if Permission.accessibility.isGranted { Tag("Granted", .ok) }
            else if PermissionReset.looksStale(askedAt: model.permissionAskedAt["accessibility"], now: Date(), granted: false) {
                // Asked a while ago and still off: often a stale entry from an older or rebuilt copy.
                VStack(alignment: .trailing, spacing: 6) {
                    HStack(spacing: 8) {
                        Tag("Needed", .accent)
                        Button("Reset and ask again") {
                            if !Permission.accessibility.resetAndAskAgain() { Permission.accessibility.openSettings() }
                            model.permissionAskedAt["accessibility"] = Date()
                            model.did("Reset. Asked macOS again", .undone)
                        }.buttonStyle(.pbPrimary)
                    }
                    Muted("Already on in System Settings? macOS may be holding on to an older copy of SonicFlow. Resetting asks again for this copy.", size: 12)
                        .multilineTextAlignment(.trailing).frame(maxWidth: 300, alignment: .trailing)
                }
            } else {
                Tag("Needed", .accent)
                Button("Open System Settings") {
                    model.ask(for: .accessibility)
                    model.permissionAskedAt["accessibility"] = Date()
                }.buttonStyle(.pbPrimary)
            }
        case .automation?:
            Tag("Asked when needed")
        case let perm?:
            if perm.isGranted { Tag("On", .ok) } else {
                Tag("Optional")
                Button("Turn on") { model.ask(for: perm) }.buttonStyle(.pb)
            }
        case nil:
            if model.prefs.surfaceServerOn { Tag("On", .ok) } else {
                Tag("Optional")
                // macOS asks for local network access the first time the server listens.
                Button("Turn on") { model.prefs.surfaceServerOn = true }.buttonStyle(.pb)
            }
        }
    }
}

// MARK: Step 3

struct SetupStep: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p
    let back: () -> Void
    let next: () -> Void
    @State private var packs: Set<String> = ["studio-utilities"]
    @State private var showDesigns = false
    let daws = ["Pro Tools", "Logic Pro", "Ableton Live", "Cubase", "Nuendo", "iZotope RX", "Something else"]

    var body: some View {
        @Bindable var model = model
        VStack(alignment: .leading, spacing: 24) {
            StepHeader(step: 3, title: "Make it yours", lead: nil)
            VStack(alignment: .leading, spacing: 10) {
                SectionTitle("What do you work in?", art: .headphones)
                FlowChips(items: daws, selected: Set(model.prefs.daws)) { name in
                    if model.prefs.daws.contains(name) {
                        model.prefs.daws.removeAll { $0 == name }
                        if let id = Self.dawPacks[name] { packs.remove(id) }
                    } else {
                        model.prefs.daws.append(name)
                        if let id = Self.dawPacks[name] { packs.insert(id) }
                    }
                }
                Muted("Pick as many as you use. Picking a DAW picks its starter pack below.", size: 13)
                if !model.prefs.daws.filter({ Self.dawPacks[$0] != nil }).isEmpty {
                    Muted("Starter pack commands find menus and buttons by their English names, so keep your DAW's language set to English. They haven't been run against every version yet: dry run one before relying on it.", size: 13)
                }
            }
            // The look is one decision fewer in the first minutes: the current design shows, with a link to change it.
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    Tag(model.prefs.design.title, .accent)
                    Muted("\(model.prefs.design.summary) Change the look any time in Settings > Appearance.", size: 13)
                    Spacer()
                    LinkButton(showDesigns ? "Done" : "Choose another look") { showDesigns.toggle() }
                }
                if showDesigns {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 160), spacing: 12)], spacing: 12) {
                    ForEach(Design.allCases, id: \.self) { d in
                        Button { model.prefs.design = d; applyDesignTheme(d) } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(d.title).font(p.ui(16, .semibold)).foregroundStyle(p.text)
                                Text(d.summary).font(p.ui(13)).foregroundStyle(p.muted).multilineTextAlignment(.leading)
                            }
                            .frame(maxWidth: .infinity, minHeight: 92, alignment: .topLeading)
                            .padding(16)
                        }
                        .buttonStyle(SelectableStyle(selected: model.prefs.design == d))
                    }
                }
                }
            }
            VStack(alignment: .leading, spacing: 10) {
                SectionTitle("Starter packs", art: .package)
                FlowChips(items: Self.packChips.map(\.chip), selected: Set(chipNames)) { toggle($0) }
            }
            Card {
                SectionTitle("Devices found", art: .plug)
                ElgatoNotice()
                Row(divider: false) {
                    ArtIcon(.decks, size: 26); Text("Stream Deck").font(p.ui(14, .semibold)); Spacer()
                    if model.streamDecks.isEmpty { Tag("None found") } else { Tag("Connected", .ok) }
                }
                ForEach(model.streamDecks) { d in StreamDeckRow(device: d) }
                if model.streamDecks.isEmpty {
                    Muted("Plugged one in? Quit Elgato's Stream Deck app first: only one app can drive a Stream Deck at a time.", size: 13)
                }
                Row {
                    ArtIcon(.keys, size: 26); Text("MIDI controller").font(p.ui(14, .semibold)); Spacer()
                    if model.midiDevices.isEmpty { Tag("None found") } else { Tag(model.midiDevices.first ?? "Connected", .ok) }
                }
                Row {
                    ArtIcon(.phone, size: 26); Text("Phone or tablet").font(p.ui(14, .semibold)); Spacer()
                    if let phone = model.connectedSurfaces.first { Tag(phone.name, .ok) }
                    else if model.pairingCode == nil { Button("Pair one") { model.startPairing() }.buttonStyle(.pb) }
                }
                // Pair here, without leaving setup: the phone joins while you finish.
                PairingCard()
            }
            HStack {
                Button("Back", action: back).buttonStyle(.pb)
                Spacer()
                Button("Finish and take the tour") { finish() }.buttonStyle(.pbPrimary)
            }
        }
    }

    static let packChips: [(chip: String, id: String)] = [
        ("Pro Tools essentials", "pro-tools-starter"), ("Logic Pro essentials", "logic-pro-starter"),
        ("Ableton Live essentials", "ableton-live-starter"), ("iZotope RX essentials", "izotope-rx-starter"),
        ("Cubase essentials", "cubase-starter"), ("Nuendo essentials", "nuendo-starter"),
        ("Session setup and templates", "studio-utilities"),
        ("Bring my SoundFlow scripts", "soundflow"), ("Import my AppleScripts", "applescript"),
    ]
    /// Picking a DAW picks its starter pack too.
    static let dawPacks = ["Pro Tools": "pro-tools-starter", "Logic Pro": "logic-pro-starter", "Ableton Live": "ableton-live-starter",
                           "iZotope RX": "izotope-rx-starter", "Cubase": "cubase-starter", "Nuendo": "nuendo-starter"]
    static let bundled: Set<String> = ["pro-tools-starter", "logic-pro-starter", "ableton-live-starter", "izotope-rx-starter", "cubase-starter", "nuendo-starter", "studio-utilities"]

    var chipNames: [String] { Self.packChips.filter { packs.contains($0.id) }.map(\.chip) }

    func toggle(_ chip: String) {
        guard let id = Self.packChips.first(where: { $0.chip == chip })?.id else { return }
        if packs.contains(id) { packs.remove(id) } else { packs.insert(id) }
    }

    func applyDesignTheme(_ d: Design) {
        switch d {
        case .console: model.prefs.themeID = "console-amber"; model.prefs.mode = .dark
        case .studio: model.prefs.themeID = "studio-light"; model.prefs.mode = .auto
        case .minimal: model.prefs.themeID = "console-graphite"
        case .touch: model.prefs.themeID = "touch-high-contrast"; model.prefs.density = .roomy
        }
    }

    func finish() {
        for id in packs where Self.bundled.contains(id) { model.installBundledPack(id) }
        if packs.contains("soundflow") { model.pendingSoundFlowImport = true; model.prefs.fromSoundFlow = true }
        if packs.contains("applescript") { model.pendingAppleScriptImport = true }
        next()
    }
}

/// Wrapping chips, selected ones with the accent border.
struct FlowChips: View {
    @Environment(\.palette) var p
    let items: [String]
    let selected: Set<String>
    let toggle: (String) -> Void
    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 8)], alignment: .leading, spacing: 8) {
            ForEach(items, id: \.self) { item in
                Button { toggle(item) } label: { Text(item).frame(maxWidth: .infinity) }
                    .buttonStyle(SelectableStyle(selected: selected.contains(item)))
                    .accessibilityAddTraits(selected.contains(item) ? .isSelected : [])
            }
        }
    }
}

// MARK: Step 4

struct TourStep: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p
    let done: () -> Void
    @State private var ran = false

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            StepHeader(step: 4, title: "Run your first command",
                       lead: "Every command shows each step as it runs. If one fails, the run log says which step and why.")
            ForEach(model.prefs.daws.compactMap(AppNames.bundleID(forName:)).filter { SetupCheck.englishMenus[$0] != nil }, id: \.self) { daw in
                DAWCheckCard(app: daw)
            }
            Card {
                ForEach(Array(tourItems.enumerated()), id: \.offset) { i, item in
                    Row(divider: i > 0) {
                        Tag("\(i + 1)", i == 0 && ran ? .ok : .plain)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.0).font(p.ui(14, .semibold)).foregroundStyle(p.text)
                            Muted(item.1, size: 13)
                        }
                        Spacer()
                    }
                }
            }
            if model.prefs.daws.contains(where: { AppNames.bundleID(forName: $0) == ProToolsFirstRun.app }) { ProToolsFirstRunCard() }
            HStack {
                Button("Open my home folder") {
                    model.run(firstCommand, trigger: "Tour")
                    ran = true
                }.buttonStyle(.pb).disabled(model.library.command(firstCommand) == nil)
                Spacer()
            }
            ShowSetupDeckCard()
            MakeFirstCommandCard()
            Card { OpenAtLoginRow() }
            HStack {
                Spacer()
                Button("Open the library") { done() }.buttonStyle(.pbPrimary)
            }
        }
    }

    /// A safe first run that proves Accessibility works. Falls back to the log-only command if the
    /// Finder test isn't installed.
    var firstCommand: String { model.library.command("util-finder-test") != nil ? "util-finder-test" : "util-hello" }

    var tourItems: [(String, String)] {
        [("Run a command", "Press Open my home folder. SonicFlow clicks Finder's Go menu for you, the same way commands click menus in your DAW. If it can't, the run log says why."),
         ("Open the palette", model.hotkeysActive
            ? "Press \(KeyChord(parsing: model.prefs.paletteHotkey)?.display ?? "Ctrl Opt Space") in any app and type part of a command name."
            : "Once Input Monitoring is on, press \(KeyChord(parsing: model.prefs.paletteHotkey)?.display ?? "Ctrl Opt Space") in any app and type part of a command name. Until then, use the menu bar icon."),
         ("Put it on a deck", "Decks hold buttons for Stream Deck, the menu bar and your phone."),
         ("Stop everything", "\(KeyChord(parsing: model.prefs.panicKey)?.display ?? "Ctrl Opt Cmd .") stops every running command and releases held keys."),
         ("Pause shortcuts", "\(KeyChord(parsing: model.prefs.pauseShortcutsKey)?.display ?? "Ctrl Opt Cmd /") lets keys reach the front app, for typing names. Press it again to turn shortcuts back on. The menu bar icon shows a pause sign meanwhile.")]
    }
}

/// Builds a real two-step macro from an app and a menu item, saves it and runs it, so the first command
/// someone makes is their own. Only items that open a window or folder are offered.
struct MakeFirstCommandCard: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p
    @State private var app = FirstCommand.finder
    @State private var choice: FirstCommand.Choice?
    @State private var name = ""
    @State private var made: Command?
    /// What happened when the command went on a deck: which deck, and where it's showing.
    @State private var shown: String?
    @State private var addingShortcut = false
    @State private var shortcutNote: String?
    /// The menu paths of each picked DAW that's open, read once, so only items it really has are offered.
    @State private var menus: [String: [[String]]] = [:]

    var body: some View {
        let apps = FirstCommand.apps(daws: model.prefs.daws.compactMap(AppNames.bundleID(forName:)), menus: menus)
        let choices = FirstCommand.choices(app: app, menuPaths: menus[app])
        let picked = choice.flatMap { c in choices.contains(c) ? c : nil } ?? choices.first
        Card {
            SectionTitle("Make your own", art: .wand)
            Muted("A command is a list of steps. This one has two: bring an app forward, then choose one of its menu items.", size: 13)
            if apps.count > 1 {
                ChoiceRow(options: apps, selection: Binding(get: { app }, set: { app = $0; choice = nil; made = nil })) { AppNames.display($0) }
            }
            FieldLabel("Choose")
            if !choices.isEmpty {
                ChoiceRow(options: choices, selection: Binding(get: { picked ?? choices[0] }, set: { choice = $0; made = nil })) { $0.path.last ?? "" }
            }
            if let picked {
                VStack(alignment: .leading, spacing: 4) {
                    Text("1  Bring \(AppNames.display(picked.app)) forward").font(p.mono(13)).foregroundStyle(p.text)
                    Text("2  Choose \(picked.menuTitle)").font(p.mono(13)).foregroundStyle(p.text)
                }
                HStack {
                    PBTextField(FirstCommand.suggestedName(picked), text: $name)
                    Button(made == nil ? "Save and run" : "Run again") {
                        if made == nil {
                            let c = FirstCommand.make(picked, name: name)
                            model.save(c)
                            made = c
                        }
                        if let made { model.run(made.id, trigger: "Tour") }
                    }.buttonStyle(.pbPrimary)
                }
            }
            if let made {
                HStack(spacing: 8) {
                    Tag("Saved", .ok)
                    Muted("\u{201C}\(made.name)\u{201D} is in your library. The editor adds more steps.", size: 13)
                }
                HStack(spacing: 10) {
                    Button("Give it a shortcut") { addingShortcut = true }.buttonStyle(.pb)
                    Muted(shortcutNote ?? "Press keys to run it\(made.app.map { " while \(AppNames.display($0)) is in front" } ?? ""), from any keyboard.", size: 13)
                }
                .sheet(isPresented: $addingShortcut) {
                    AddShortcutSheet(command: made) { note in
                        if let note { shortcutNote = note }
                        addingShortcut = false
                    }
                }
                HStack(spacing: 10) {
                    Button(shown == nil ? "Put it on a deck" : "Show the deck again") { putOnDeck(made) }.buttonStyle(.pb)
                    if let shown { Muted(shown, size: 13) }
                    else { Muted("It goes on a free key of your \(AppNames.display(made.app ?? "")) deck, or a My commands deck, and shows on your Stream Deck and phones.", size: 13) }
                }
            }
        }
        .onAppear(perform: readMenus)
    }
}

extension MakeFirstCommandCard {
    /// Reads the menu bar of each picked DAW that's open. An app that isn't open, or can't be read without
    /// Accessibility, is left out of `menus`, which keeps its usual list (or none, for apps that need confirming).
    func readMenus() {
        guard AXIsProcessTrusted() else { return }
        var found: [String: [[String]]] = [:]
        for id in model.prefs.daws.compactMap(AppNames.bundleID(forName:)) {
            guard let running = NSRunningApplication.runningApplications(withBundleIdentifier: id).first else { continue }
            let paths = AXMenu.allPaths(in: AXNode.app(pid: running.processIdentifier))
            if !paths.isEmpty { found[id] = paths }
        }
        menus = found
    }

    /// Puts the new command on a key and shows that deck on every connected Stream Deck and phone, so the
    /// first thing made in setup ends up on the hardware.
    func putOnDeck(_ command: Command) {
        let decks = model.library.decks.values.map(\.value)
        var deck = decks.first { $0.buttons.contains { $0.commandID == command.id } }
        if deck == nil, let placed = FirstCommand.placeOnDeck(command, decks: decks) {
            model.save(placed)
            deck = placed
        }
        guard let deck else { return }
        let key = (deck.buttons.first { $0.commandID == command.id }?.position).map { "key \($0 + 1)" } ?? "a key"
        do {
            let result = try model.showDeck(deck.id, on: nil)
            shown = "On \(key) of \(deck.name). " + (result.hasPrefix("No Stream Deck") ? "Connect a Stream Deck, or pair a phone in Devices, to press it there." : result + ".")
        } catch {
            shown = "On \(key) of \(deck.name)."
        }
        model.did("On \(key) of \(deck.name)")
        model.selectedDeckID = deck.id
    }
}

/// "Check my Pro Tools": is it open, which version, are its menus in English, and what does a dry run of its commands find?
/// Nothing is clicked.
struct DAWCheckCard: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p
    let app: String
    @State private var checking = false
    @State private var progress = (done: 0, total: 0)
    @State private var english: Bool?
    @State private var summary: SetupCheck.Summary?
    @State private var note: String?
    @State private var settingNotes: [String] = []
    /// Apps reached over OSC for this DAW, such as AbletonOSC, and whether they answered.
    @State private var oscChecks: [Workspace.OSCCheck] = []
    /// For Live: whether AbletonOSC is in its Remote Scripts folder, read when the card shows and on each check.
    @State private var oscSetup: AbletonOSCSetup.State?
    /// For Pro Tools: whether its scripting SDK answered, with the session it has open.
    @State private var sdkCheck: PTSL.Check?

    var name: String { AppNames.display(app) }

    var body: some View {
        Card {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    SectionTitle("Check my \(name)")
                    Muted("Looks for every menu item and control the \(name) commands use, without clicking anything. Open \(name) with a session first.", size: 13)
                }
                Spacer()
                Button(checking ? "Checking \(progress.done) of \(progress.total)…" : "Check") { check() }
                    .buttonStyle(.pbPrimary).disabled(checking)
            }
            if let note { Muted(note, size: 13) }
            if let doc = SetupCheck.gettingStarted[app] {
                LinkButton("Getting started with \(name)") { model.openHelp(doc) }
            }
            if english == false {
                Row { Tag("Menus", .error); Muted("\(name)'s menus don't look English. The starter commands find menu items by their English names, so switch \(name) to English for them to work.", size: 13) }
            }
            ForEach(settingNotes, id: \.self) { n in Row { Tag("Setting", .accent); Muted(n, size: 13) } }
            if let sdkCheck {
                Row {
                    Tag(sdkCheck.status.rawValue, sdkCheck.status == .answering ? .ok : sdkCheck.status == .noSession ? .accent : .error)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Pro Tools scripting SDK").font(p.ui(13, .semibold)).foregroundStyle(p.text)
                        Muted(sdkCheck.text, size: 13)
                    }
                }
            }
            ForEach(oscChecks, id: \.pack) { c in Row { Tag(c.answering ? "Answering" : "OSC", c.answering ? .ok : .accent); Muted("\(c.pack): \(c.message)", size: 13) } }
            if let oscSetup {
                Row {
                    Tag("AbletonOSC", oscSetup == .installed ? .ok : .accent)
                    VStack(alignment: .leading, spacing: 6) {
                        Muted(AbletonOSCSetup.message(oscSetup), size: 13)
                        HStack(spacing: 8) {
                            Button("Open Remote Scripts folder") { openRemoteScripts() }.buttonStyle(.pbSmall)
                            if oscSetup != .installed {
                                Button("Get AbletonOSC") { if let u = URL(string: AbletonOSCSetup.downloadURL) { NSWorkspace.shared.open(u) } }.buttonStyle(.pbSmall)
                            }
                        }
                    }
                }
            }
            if let summary {
                let unchecked = summary.missing.isEmpty && summary.found.isEmpty && !summary.notCheckable.isEmpty
                Row { Tag(unchecked ? "Not checked" : summary.missing.isEmpty ? "Ready" : "Check", summary.missing.isEmpty && !unchecked ? .ok : .accent); Text(summary.headline).font(p.ui(14)).foregroundStyle(p.text) }
                if !summary.notCheckable.isEmpty {
                    Muted("Commands that press keys rely on \(name)'s default shortcuts. Try one, such as \(summary.notCheckable[0]), from the deck to be sure.", size: 12)
                }
                ForEach(Array(summary.missing.prefix(5).enumerated()), id: \.offset) { _, m in
                    Row { VStack(alignment: .leading, spacing: 2) { Text(m.name).font(p.ui(13, .semibold)).foregroundStyle(p.text); Muted(m.why, size: 12) } }
                }
                if summary.missing.count > 5 { Muted("And \(summary.missing.count - 5) more. Troubleshooting > Run update check lists them all.", size: 12) }
            }
        }
        .onAppear { readOSCSetup() }
    }

    /// Asks Pro Tools over its scripting SDK for the open session and its tracks. Needs no permission.
    static func checkSDK() async -> PTSL.Check {
        await Task.detached {
            do {
                var answers: [String: JSONValue] = [:]
                for command in PTSL.sessionCommands { answers[command] = try? PTSLClient.shared.send(command, body: nil) }
                // GetSessionName alone says why when nothing answers.
                if answers["GetSessionName"] == nil { _ = try PTSLClient.shared.send("GetSessionName", body: nil) }
                let list = try? PTSLClient.shared.send("GetTrackList", body: PTSL.trackListBody)
                return PTSL.check(session: PTSL.sessionInfo(answers), trackCount: list.map { PTSL.tracks($0).count }, error: nil)
            } catch {
                return PTSL.check(session: nil, trackCount: nil, error: error.localizedDescription)
            }
        }.value
    }

    /// AbletonOSC is optional, so only Live's card shows it.
    func readOSCSetup() {
        guard app == "com.ableton.live" else { return }
        oscSetup = AbletonOSCSetup.state(home: FileManager.default.homeDirectoryForCurrentUser)
    }

    /// Opens Live's Remote Scripts folder in Finder, making it first if it's missing.
    func openRemoteScripts() {
        let folder = AbletonOSCSetup.remoteScripts(home: FileManager.default.homeDirectoryForCurrentUser)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            NSWorkspace.shared.open(folder)
        } catch {
            note = "Couldn't make \(folder.path): \(error.localizedDescription)"
        }
        readOSCSetup()
    }

    func check() {
        guard let running = NSRunningApplication.runningApplications(withBundleIdentifier: app).first else {
            note = model.host.appVersion(app) == nil ? "\(name) isn't installed on this Mac." : "Open \(name) with a session, then press Check."
            return
        }
        let version = model.host.appVersion(app)
        readOSCSetup()
        note = "\(name)\(version.map { " " + $0 } ?? "") is open."
        settingNotes = SetupCheck.settingNotes(app: app, spansDisplays: UserDefaults(suiteName: "com.apple.spaces")?.object(forKey: "spans-displays") as? Bool,
                                               displays: NSScreen.screens.count, version: version)
        if AXIsProcessTrusted() {
            let bar = AXNode.app(pid: running.processIdentifier).node(kAXMenuBarAttribute)
            english = SetupCheck.menusLookEnglish(app: app, titles: bar?.children.compactMap(\.title) ?? [])
        } else {
            note = (note ?? "") + " Allow Accessibility first, or nothing can be found."
        }
        let commands = model.library.sortedCommands.filter { $0.app == app }
        progress = (0, commands.count)
        checking = true
        summary = nil
        let engine = model.engine
        Task {
            var runs: [RunRecord] = []
            for c in commands {
                runs.append(await Task.detached { await engine.run(c, options: RunOptions(dryRun: true, trigger: "Setup check", reviewed: true)) }.value)
                progress.done += 1
            }
            summary = SetupCheck.summarize(runs)
            oscChecks = await model.workspace.checkOSCFeedback(app: app)
            if AppFamily.canonical(app) == "com.avid.ProTools" { sdkCheck = await Self.checkSDK() }
            checking = false
            model.prefs.checkedDAW = true
        }
    }
}

/// Ends setup with your DAW's deck on the Stream Deck or phone you just connected.
struct ShowSetupDeckCard: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p
    @State private var result: String?
    @State private var surfaceResult: String?

    var body: some View {
        if let surface = model.setupSurface, !model.connectedSurfaces.isEmpty {
            Card {
                SectionTitle("Put \(surface.name) on your phone")
                Muted("A layout made for \(ListFormatter.localizedString(byJoining: model.connectedSurfaces.map(\.name))) with big keys, shown now. Its keys can open your decks too.", size: 13)
                HStack {
                    Button("Show \(surface.name)") {
                        do { surfaceResult = try model.showDeck(surface.id, on: nil); model.did("Showed \(surface.name)") } catch { surfaceResult = "\(error)" }
                    }.buttonStyle(.pb)
                    if let surfaceResult { Muted(surfaceResult, size: 13) }
                }
            }
        }
        if let deck = model.setupDeck {
            let devices = model.streamDecks.map { model.name(of: $0) } + model.connectedSurfaces.map(\.name)
            Card {
                SectionTitle("Put \(deck.name) on your device")
                if devices.isEmpty {
                    Muted("Connect a Stream Deck or pair a phone (the step before this one, or Devices), then show \(deck.name) on it here.", size: 13)
                } else {
                    Muted("Shows the \(deck.name) deck (\(deck.columns) × \(deck.rows)) on \(ListFormatter.localizedString(byJoining: devices)) now. Decks still follow the app in front.", size: 13)
                }
                HStack {
                    Button("Show \(deck.name)") {
                        do { result = try model.showDeck(deck.id, on: nil); model.did("Showed \(deck.name)") } catch { result = "\(error)" }
                    }.buttonStyle(.pb).disabled(devices.isEmpty)
                    if let result { Muted(result, size: 13) }
                }
            }
        }
    }
}


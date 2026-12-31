import SwiftUI
import AppKit
import CoreImage
import CoreImage.CIFilterBuiltins
import Engine
import Actions
import Triggers
import Server

struct ConnectionsScreen: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p
    @State private var extraApps: [String] = UserDefaults.standard.stringArray(forKey: "connections.apps") ?? []
    @State private var automationTick = 0

    static let knownApps: [(bundle: String, how: String)] = [
        ("com.avid.ProTools", "Scripting SDK and UI control"),
        ("com.apple.logic10", "Control surface and UI control"),
        ("com.ableton.live", "UI control and MIDI"),
        ("com.izotope.RX", "UI control"),
        ("com.steinberg.cubase", "UI control and key commands"),
        ("com.steinberg.nuendo", "UI control and key commands"),
    ]

    var body: some View {
        Page(eyebrow: nil, title: "Devices", art: .keys, subtitle: Screen.connections.purpose) {
            Button("Scan again") { model.scanAgain() }.buttonStyle(.pb)
        } content: {
            hardware
            midi
            osc
            apps
            PhonesSection()
            later
        }
    }

    // MARK: Hardware

    var hardware: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionTitle("Hardware", art: .plug).padding(.bottom, 8)
            ElgatoNotice()
            if model.streamDecks.isEmpty {
                EmptyRow(.decks, "No Stream Deck found. Plug one in and it shows up here. Close the Elgato app first: only one app can use a Stream Deck at a time.")
            }
            ForEach(model.streamDecks) { d in StreamDeckRow(device: d, showDeck: true) }
            // X-keys keypads and the foot pedal, by model. Their keys are set on Triggers, with Learn.
            ForEach(Array(model.keypads.enumerated()), id: \.offset) { _, name in
                Row {
                    ArtIcon(name.hasSuffix("foot pedal") ? .shoe : .keyboard, size: 26)
                    Text(name).font(p.ui(14)).foregroundStyle(p.text)
                    Spacer()
                    let set = XKeysModel.model(named: name).map { XKeysLights.bound(model.library.triggers, model: $0).count } ?? 0
                    Muted(set == 1 ? "1 key set" : "\(set) keys set", size: 13)
                    Button("Set keys") { model.screen = .triggers }.buttonStyle(.pbSmall)
                        .help(name.hasSuffix("foot pedal") ? "Add a trigger and press Learn, then a pedal" : "Add a trigger and press Learn, then a key. Keys with a trigger light up.")
                }
            }
        }
    }

    // MARK: MIDI

    var midi: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                SectionTitle("MIDI controllers", art: .keys)
                Spacer()
                if model.learning != nil {
                    Tag("Listening", .accent)
                    Button("Cancel") { model.learning = nil }.buttonStyle(.pbSmall)
                } else {
                    Button("Add") { learnMIDI() }.buttonStyle(.pbSmall).accessibilityLabel("Add a MIDI controller")
                }
            }.padding(.bottom, 8)
            if model.learning != nil { Row { Muted("Press any pad to learn it.") } }
            if model.midiDevices.isEmpty { EmptyRow(.keys, "No MIDI controllers found.") }
            ForEach(model.midiDevices, id: \.self) { name in
                Row {
                    Text(name).font(p.ui(14)).foregroundStyle(p.text)
                    Spacer()
                    let n = model.library.triggers.filter { if case .midi(let m) = $0.input { return m.source == nil || m.source == name }; return false }.count
                    Muted(n == 1 ? "1 trigger" : "\(n) triggers", size: 13)
                    Tag("Connected", .ok)
                }
            }
        }
    }

    func learnMIDI() {
        model.learning = { input in
            // A learned pad opens the Triggers screen with a new trigger ready to assign.
            model.lastLearned = input
            model.screen = .triggers
        }
    }

    // MARK: OSC

    var osc: some View {
        @Bindable var model = model
        return Card {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    SectionTitle("OSC", art: .antenna)
                    Muted(model.prefs.oscOn ? "Listening on UDP port \(model.prefs.oscPort). Send /sonicflow/run with a command ID." : "Listening is off", size: 13)
                }
                Spacer()
                if model.prefs.oscOn {
                    TextField("Port", value: $model.prefs.oscPort, format: .number.grouping(.never))
                        .textFieldStyle(.roundedBorder).frame(width: 80)
                    Button("Turn off") { model.prefs.oscOn = false }.buttonStyle(.pb)
                } else {
                    Button("Turn on") { model.prefs.oscOn = true }.buttonStyle(.pbPrimary)
                }
            }
        }
    }

    // MARK: Apps

    var apps: some View {
        let _ = automationTick
        let list = Self.knownApps.map(\.bundle) + extraApps
        return VStack(alignment: .leading, spacing: 0) {
            SectionTitle("Apps", art: .laptop).padding(.bottom, 8)
            ForEach(list, id: \.self) { bundle in
                Row {
                    AppIcon(bundleID: bundle, size: 34, fades: true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(AppNames.display(bundle)).font(p.ui(14, .semibold)).foregroundStyle(p.text)
                        Muted(Self.knownApps.first { $0.bundle == bundle }?.how ?? "Works through UI control", size: 13)
                    }
                    Spacer()
                    appStatus(bundle)
                }
            }
            Row {
                ArtIcon(.puzzle, size: 29).frame(width: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Any other Mac app").font(p.ui(14, .semibold)).foregroundStyle(p.text)
                    Muted("Works through UI control", size: 13)
                }
                Spacer()
                Button("Add app") { addApp() }.buttonStyle(.pbSmall)
            }
        }
    }

    @ViewBuilder func appStatus(_ family: String) -> some View {
        // A family such as iZotope RX counts whichever version is installed; permissions go to that version's ID.
        let url = MacActions.installedURL(family)
        let bundle = MacActions.running(family)?.bundleIdentifier ?? url.flatMap { Bundle(url: $0)?.bundleIdentifier } ?? family
        let installed = url != nil
        if !installed {
            Tag("Not installed")
        } else if !Permission.accessibility.isGranted {
            Muted("Needs Accessibility permission", size: 13)
            Button("Allow") { model.ask(for: .accessibility) }.buttonStyle(.pbSmall).accessibilityLabel("Allow Accessibility for \(AppNames.display(family))")
        } else if NSRunningApplication.runningApplications(withBundleIdentifier: bundle).isEmpty {
            Tag("Ready", .ok)
        } else if !Permission.automation(for: bundle, ask: false) {
            Muted("Needs Automation permission", size: 13)
            Button("Allow") { _ = Permission.automation(for: bundle, ask: true); automationTick += 1; model.did("Asked macOS for Automation", .looking) }.buttonStyle(.pbSmall).accessibilityLabel("Allow Automation for \(AppNames.display(family))")
        } else {
            Tag("Ready", .ok)
        }
    }

    func addApp() {
        let panel = NSOpenPanel()
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowedContentTypes = [.application]
        guard panel.runModal() == .OK, let url = panel.url, let id = Bundle(url: url)?.bundleIdentifier else { return }
        if !extraApps.contains(id) && !Self.knownApps.contains(where: { $0.bundle == id }) {
            extraApps.append(id)
            UserDefaults.standard.set(extraApps, forKey: "connections.apps")
            model.did("Added \(AppNames.display(id))", .added)
        } else {
            model.did("\(AppNames.display(id)) is already in the list")
        }
    }

    // MARK: Later

    var later: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack { SectionTitle("Delivery and AI", art: .rocket); Tag("Later version") }.padding(.bottom, 8)
            ForEach(["Dropbox", "Google Drive", "Frame.io"], id: \.self) { s in
                Row {
                    ArtIcon(s == "Frame.io" ? .clapper : .cloud, size: 26)
                    Text(s).font(p.ui(14)).foregroundStyle(p.text)
                    Spacer()
                    Button("Connect") {}.buttonStyle(.pbSmall).disabled(true).accessibilityLabel("Connect \(s)")
                }
            }
            Row {
                ArtIcon(.robot, size: 26)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Assistant").font(p.ui(14)).foregroundStyle(p.text)
                    Muted("Local model on this Mac", size: 13)
                }
                Spacer()
                Button("Add API key") {}.buttonStyle(.pbSmall).disabled(true)
            }
            Muted("Upload steps work today through a shell step or a synced folder. Direct connections come in a later version.", size: 13).padding(.top, 8)
        }
        .opacity(0.75)
    }
}

/// Phones and tablets: turn the server on, show a pairing code and QR, list and revoke paired devices.
struct PhonesSection: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p

    var body: some View {
        @Bindable var model = model
        let _ = model.permissionsTick
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                SectionTitle("Phones and tablets", art: .phone)
                Spacer()
                if model.prefs.surfaceServerOn {
                    Button("Stop sharing") { model.prefs.surfaceServerOn = false }.buttonStyle(.pbSmall)
                }
                Button("Pair") { model.startPairing() }.buttonStyle(.pbPrimary)
            }.padding(.bottom, 8)
            if let err = model.serverError { Row { Text(err).font(p.ui(13)).foregroundStyle(p.error) } }
            PairingCard()
            let devices = model.workspace.pairing.devices
            if devices.isEmpty && model.pairingCode == nil {
                EmptyRow(.phone, "No phones or tablets paired. Pair one to run commands and see your decks from anywhere in the room.")
            }
            ForEach(devices) { d in
                Row {
                    ArtIcon(.phone, size: 30)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(d.name).font(p.ui(14, .semibold)).foregroundStyle(p.text)
                        Muted("Paired. Can run commands and read state." + (d.lastSeen.map { " Last seen \($0.formatted(.relative(presentation: .named)))." } ?? ""), size: 13)
                    }
                    Spacer()
                    if model.workspace.server?.connectedDevices.contains(where: { $0.id == d.id }) == true { Tag("Connected", .ok) }
                    Button("Revoke") { model.revoke(d) }.buttonStyle(.pbSmall)
                }
            }
        }
    }
}

struct QRCode: View {
    @Environment(\.palette) var p
    let text: String
    var label = "QR code for pairing"
    var body: some View {
        if let img = Self.image(text) {
            Image(nsImage: img).interpolation(.none).resizable().scaledToFit()
                .padding(8).background(.white, in: RoundedRectangle(cornerRadius: p.radius))
                .accessibilityLabel(label)
        }
    }

    static func image(_ text: String) -> NSImage? {
        let f = CIFilter.qrCodeGenerator()
        f.message = Data(text.utf8)
        f.correctionLevel = "M"
        guard let out = f.outputImage?.transformed(by: CGAffineTransform(scaleX: 8, y: 8)) else { return nil }
        let rep = NSCIImageRep(ciImage: out)
        let img = NSImage(size: rep.size)
        img.addRepresentation(rep)
        return img
    }
}

/// Shown while another app that can drive Stream Decks is open (Elgato's app, SoundFlow), since it holds the devices.
struct ElgatoNotice: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p
    @State private var holders: [StreamDeckSetup.Holder] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(holders, id: \.name) { h in
                Row(divider: false) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(h.name) is open").font(p.ui(14, .semibold)).foregroundStyle(p.text)
                        Muted("Only one app can use a Stream Deck at a time. Quit it and SonicFlow looks for your devices again. \(h.detail)", size: 13)
                    }
                    Spacer()
                    // Both may open again at login; macOS's Login Items list is where to stop that.
                    Button("Login Items") { Permission.open(.loginItems) }.buttonStyle(.pb)
                    Button("Quit \(h.name.hasPrefix("Elgato") ? "Elgato's app" : h.name)") {
                        model.quitStreamDeckHolder(h.name); holders.removeAll { $0 == h }
                    }.buttonStyle(.pbPrimary)
                }
            }
        }
        .task {
            while !Task.isCancelled {
                holders = model.streamDeckHolders
                try? await Task.sleep(nanoseconds: 2_000_000_000)
            }
        }
    }
}

/// One connected Stream Deck: its name, brightness, a flash to find it and, optionally, the deck it starts on.
struct StreamDeckRow: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p
    let device: StreamDeckManager.Device
    var showDeck = false

    var body: some View {
        Row {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    TextField(device.model.name, text: Binding(
                        get: { model.prefs.streamDeckNames[device.id] ?? "" },
                        set: { model.prefs.streamDeckNames[device.id] = $0.isEmpty ? nil : $0 }))
                        .textFieldStyle(.roundedBorder).frame(maxWidth: 220)
                        .accessibilityLabel("Name for \(model.name(of: device))")
                    Button("Identify") { model.identify(device) }.buttonStyle(.pbSmall)
                        .help("Flash this Stream Deck so you can tell which one it is")
                }
                Muted(caption, size: 13)
                HStack(spacing: 8) {
                    Image(systemName: "sun.min").foregroundStyle(p.muted).accessibilityHidden(true)
                    PBSlider("Brightness", value: Binding(
                        get: { Double(StreamDeckSetup.brightness(model.prefs.streamDeckBrightness[device.id])) },
                        set: { model.setBrightness(Int($0), for: device) }),
                        in: Double(StreamDeckSetup.brightnessRange.lowerBound)...Double(StreamDeckSetup.brightnessRange.upperBound), step: 5)
                        .frame(maxWidth: 220)
                    Image(systemName: "sun.max").foregroundStyle(p.muted).accessibilityHidden(true)
                }
            }
            Spacer()
            if showDeck {
                Menu {
                    ForEach(model.library.sortedDecks.filter { $0.parentID == nil }) { deck in
                        Button(deck.name) { model.pin(deck, to: device) }
                    }
                } label: { MenuLabel("Starts on") }.pbMenu(.pbSmall)
            }
            Tag("Connected", .ok)
        }
    }

    var caption: String {
        let deck = model.deckOnStreamDeck[device.id].flatMap(model.library.deck) ?? model.defaultDeck(for: device)
        var parts = [device.model.name]
        if let deck { parts.append("Showing the \(deck.name) deck") } else { parts.append("No deck fits this size yet") }
        if device.model.dials > 0 { parts.append("\(device.model.dials) knobs") }
        return parts.joined(separator: " · ")
    }
}

/// The code and QR code a phone pairs with, while pairing is on. Used in Connections and in setup.
struct PairingCard: View {
    @Environment(AppModel.self) var model
    @Environment(\.palette) var p

    var body: some View {
        if let code = model.pairingCode, let url = model.pairingURL {
            Card(highlight: p.accent) {
                HStack(alignment: .top, spacing: 20) {
                    QRCode(text: url).frame(width: 150, height: 150)
                    VStack(alignment: .leading, spacing: 8) {
                        GroupLabel("Pairing code")
                        Text(code).font(p.mono(30, .semibold)).foregroundStyle(p.text).textSelection(.enabled)
                        Muted("Scan the code with the phone's camera, or open this address in Safari or Chrome on the same Wi-Fi and enter the code.", size: 13)
                        Text(model.surfaceURL ?? "").font(p.mono(13)).foregroundStyle(p.accent).textSelection(.enabled)
                        if let fp = model.workspace.certificateFingerprint {
                            Muted("The browser will warn about this Mac's own certificate. Check it matches: \(fp.prefix(23))…", size: 12)
                            Muted("To go on: in Safari on iPhone or iPad, tap Show Details, then visit this website. In Chrome on Android, tap Advanced, then Proceed. If the warning stays, reload the page. The names can differ between versions.", size: 12)
                        }
                        Muted("The code works for 10 minutes.", size: 12)
                        Button("Done") { model.pairingCode = nil; model.workspace.pairing.cancelPairing(); model.did("Stopped pairing", .off) }.buttonStyle(.pbSmall)
                    }
                }
            }
            .padding(.bottom, 8)
        }
    }
}

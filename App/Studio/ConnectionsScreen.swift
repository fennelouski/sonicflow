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
        ("com.izotope.RX10", "UI control"),
    ]

    var body: some View {
        Page(eyebrow: "Hardware, apps and services", title: "Connections") {
            Button("Scan again") { model.rescanHardware() }.buttonStyle(.pb)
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
            SectionTitle("Hardware").padding(.bottom, 8)
            if model.streamDecks.isEmpty {
                Row { Muted("No Stream Deck found. Plug one in and it shows up here. Close the Elgato app first: only one app can use a Stream Deck at a time.") }
            }
            ForEach(model.streamDecks) { d in
                Row {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(d.model.name).font(p.ui(14, .semibold)).foregroundStyle(p.text)
                        Muted(caption(d), size: 13)
                    }
                    Spacer()
                    Menu("Deck") {
                        ForEach(model.library.sortedDecks.filter { $0.parentID == nil }) { deck in
                            Button(deck.name) { model.deckOnStreamDeck[d.id] = deck.id; model.refreshStreamDecks() }
                        }
                    }.menuStyle(.borderlessButton).fixedSize()
                    Tag("Connected", .ok)
                }
            }
        }
    }

    func caption(_ d: StreamDeckManager.Device) -> String {
        let deck = model.deckOnStreamDeck[d.id].flatMap(model.library.deck) ?? model.defaultDeck(for: d)
        var parts: [String] = []
        if let deck { parts.append("Showing the \(deck.name) deck") }
        if d.model.dials > 0 { parts.append("\(d.model.dials) knobs") }
        return parts.isEmpty ? "No deck fits this size yet" : parts.joined(separator: " · ")
    }

    // MARK: MIDI

    var midi: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                SectionTitle("MIDI controllers")
                Spacer()
                if model.learning != nil {
                    Tag("Listening", .accent)
                    Button("Cancel") { model.learning = nil }.buttonStyle(.pbSmall)
                } else {
                    Button("Add") { learnMIDI() }.buttonStyle(.pbSmall)
                }
            }.padding(.bottom, 8)
            if model.learning != nil { Row { Muted("Press any pad to learn it.") } }
            if model.midiDevices.isEmpty { Row { Muted("No MIDI controllers found.") } }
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
                    SectionTitle("OSC")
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
            SectionTitle("Apps").padding(.bottom, 8)
            ForEach(list, id: \.self) { bundle in
                Row {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(AppNames.display(bundle)).font(p.ui(14, .semibold)).foregroundStyle(p.text)
                        Muted(Self.knownApps.first { $0.bundle == bundle }?.how ?? "Works through UI control", size: 13)
                    }
                    Spacer()
                    appStatus(bundle)
                }
            }
            Row {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Any other Mac app").font(p.ui(14, .semibold)).foregroundStyle(p.text)
                    Muted("Works through UI control", size: 13)
                }
                Spacer()
                Button("Add app") { addApp() }.buttonStyle(.pbSmall)
            }
        }
    }

    @ViewBuilder func appStatus(_ bundle: String) -> some View {
        let installed = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundle) != nil
        if !installed {
            Tag("Not installed")
        } else if !Permission.accessibility.isGranted {
            Muted("Needs Accessibility permission", size: 13)
            Button("Allow") { Permission.accessibility.request() }.buttonStyle(.pbSmall)
        } else if NSRunningApplication.runningApplications(withBundleIdentifier: bundle).isEmpty {
            Tag("Ready", .ok)
        } else if !Permission.automation(for: bundle, ask: false) {
            Muted("Needs Automation permission", size: 13)
            Button("Allow") { _ = Permission.automation(for: bundle, ask: true); automationTick += 1 }.buttonStyle(.pbSmall)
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
        }
    }

    // MARK: Later

    var later: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack { SectionTitle("Delivery and AI"); Tag("Later version") }.padding(.bottom, 8)
            ForEach(["Dropbox", "Google Drive", "Frame.io"], id: \.self) { s in
                Row {
                    Text(s).font(p.ui(14)).foregroundStyle(p.text)
                    Spacer()
                    Button("Connect") {}.buttonStyle(.pbSmall).disabled(true)
                }
            }
            Row {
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
                SectionTitle("Phones and tablets")
                Spacer()
                if model.prefs.surfaceServerOn {
                    Button("Stop sharing") { model.prefs.surfaceServerOn = false }.buttonStyle(.pbSmall)
                }
                Button("Pair") { model.startPairing() }.buttonStyle(.pbPrimary)
            }.padding(.bottom, 8)
            if let err = model.serverError { Row { Text(err).font(p.ui(13)).foregroundStyle(p.error) } }
            if let code = model.pairingCode, let url = model.pairingURL {
                Card(highlight: p.accent) {
                    HStack(alignment: .top, spacing: 20) {
                        QRCode(text: url).frame(width: 150, height: 150)
                        VStack(alignment: .leading, spacing: 8) {
                            MonoLabel("Pairing code")
                            Text(code).font(p.mono(30, .semibold)).foregroundStyle(p.text).textSelection(.enabled)
                            Muted("Scan the code with the phone's camera, or open this address in Safari or Chrome on the same Wi-Fi and enter the code.", size: 13)
                            Text(model.surfaceURL ?? "").font(p.mono(13)).foregroundStyle(p.accent).textSelection(.enabled)
                            if let fp = model.workspace.certificateFingerprint {
                                Muted("The browser will warn about this Mac's own certificate. Check it matches: \(fp.prefix(23))…", size: 12)
                            }
                            Muted("The code works for 10 minutes.", size: 12)
                            Button("Done") { model.pairingCode = nil; model.workspace.pairing.cancelPairing() }.buttonStyle(.pbSmall)
                        }
                    }
                }.padding(.bottom, 8)
            }
            let devices = model.workspace.pairing.devices
            if devices.isEmpty && model.pairingCode == nil {
                Row { Muted("No phones or tablets paired. Pair one to run commands and see your decks from anywhere in the room.") }
            }
            ForEach(devices) { d in
                Row {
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
    let text: String
    var body: some View {
        if let img = Self.image(text) {
            Image(nsImage: img).interpolation(.none).resizable().scaledToFit()
                .padding(8).background(.white, in: RoundedRectangle(cornerRadius: 8))
                .accessibilityLabel("QR code for pairing")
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

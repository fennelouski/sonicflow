import SwiftUI
import AVFoundation
import Remote

/// Scan the Mac's QR code, or pick or type a Mac and enter its code.
struct PairScreen: View {
    @Environment(RemoteStore.self) private var store
    @Environment(\.look) private var look
    var done: (() -> Void)?

    @State private var scanning = false
    @State private var typing = false
    @State private var chosen: DiscoveredMac?
    @State private var address = ""
    @State private var code = ""
    @State private var busy = false
    @State private var problem: String?
    @State private var problems = 0
    @State private var noAddress = 0
    @State private var noCode = 0
    @Environment(\.accessibilityReduceMotion) private var still
    @FocusState private var field: Field?
    enum Field { case address, code }
    /// A certificate to compare by eye, when the QR code didn't vouch for it.
    @State private var check: Check?

    struct Check: Identifiable { var id: String { certificate.hex }; var address: MacAddress; var code: String; var certificate: CertificateFingerprint; var name: String }

    private var hasCamera: Bool { AVCaptureDevice.default(for: .video) != nil }

    var body: some View {
        ScrollViewReader { scroll in ScrollView {
            VStack(spacing: 20) {
                VStack(spacing: 10) {
                    Hero(art: .phone).padding(.top, done == nil ? 28 : 0).padding(.bottom, 6)
                    Text("Pair with your Mac").font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
                    Text("In SonicFlow on the Mac, open Devices and press Pair.").foregroundStyle(look.muted)
                }
                .multilineTextAlignment(.center)

                if hasCamera { Button { store.tick(); problem = nil; scanning = true } label: { Label("Scan the QR code", systemImage: "qrcode.viewfinder") }.buttonStyle(MainButtonStyle()) }

                nearby

                if typing || !hasCamera { form.transition(still ? .opacity : .move(edge: .top).combined(with: .opacity)) } else {
                    Button { store.tick(); typing = true; field = .address } label: { Label("Enter an address instead", systemImage: "keyboard") }.buttonStyle(MainButtonStyle(quiet: true))
                }

                if let problem {
                    HStack(spacing: 12) { ToneMark(tone: .failed); Text(problem).font(.subheadline).foregroundStyle(look.error).frame(maxWidth: .infinity, alignment: .leading) }
                        .modifier(Shake(count: problems)).transition(.opacity)
                        .accessibilityElement(children: .combine)
                }
                if done == nil { Button { store.tick(); store.startDemo() } label: { Label("Look around without a Mac", systemImage: "eyes") }.buttonStyle(MainButtonStyle(quiet: true)) }
            }
            .padding(24)
            .frame(maxWidth: 480)
            .frame(maxWidth: .infinity)
            .animation(still ? .fade : .move, value: typing)
            .animation(.fade, value: problem)
        }
        // Room for the boxes and Pair over the keyboard, once it's up.
        .onChange(of: field) { _, now in
            guard now != nil else { return }
            Task { try? await Task.sleep(for: .milliseconds(350)); withAnimation(.move.unless(still)) { scroll.scrollTo("pair", anchor: .bottom) } }
        } }
        .disabled(busy)
        .overlay {
            ZStack {
                if busy {
                    ProgressView("Pairing…").padding(28).lit(RoundedRectangle(cornerRadius: look.cardCorner), up: true).shadow(color: .black.opacity(0.4), radius: 12, y: 4)
                        .transition(still ? .opacity : .scale(scale: 0.9).combined(with: .opacity))
                }
            }
            .animation(still ? .fade : .move, value: busy)
        }
        .fullScreenCover(isPresented: $scanning) { Scanner { PairingLink($0) != nil } done: { scanned($0) } cancel: { scanning = false } }
        .alert("Is this your Mac?", isPresented: Binding(get: { check != nil }, set: { if !$0 { check = nil } }), presenting: check) { c in
            Button("It matches") { pair(c.address, c.code, c.certificate, c.name) }
            Button("Cancel", role: .cancel) {}
        } message: { c in Text("Compare this with the letters beside the pairing code on the Mac:\n\n\(c.certificate.short)…") }
        .onChange(of: store.openedLink, initial: true) { _, link in if let link { store.openedLink = nil; use(link) } }
        .onAppear { store.browser.start() }
    }

    private var nearby: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack { Text("Macs on this network").font(.headline).accessibilityAddTraits(.isHeader); Spacer(); if store.browser.macs.isEmpty && !store.browser.blocked { ProgressView().accessibilityLabel("Looking") } }.padding(.bottom, 6)
            if store.browser.blocked {
                Text("SonicFlow can't see your network. Turn on Local Network for it in Settings.").font(.subheadline).foregroundStyle(look.muted)
                Button { if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) } } label: { Label("Open Settings", systemImage: "gear") }
                    .buttonStyle(MainButtonStyle(quiet: true)).padding(.top, 10)
            } else if store.browser.macs.isEmpty {
                Text("Looking… The Mac needs Phones and tablets turned on, under Devices.").font(.subheadline).foregroundStyle(look.muted)
            }
            ForEach(store.browser.macs) { m in
                Button { store.tick(); chosen = m; address = m.address.display; typing = true; field = .code } label: {
                    HStack(spacing: 12) {
                        ArtIcon(.laptop, size: 32)
                        Text(m.name).foregroundStyle(look.text)
                        Spacer()
                        if chosen == m { ToneMark(tone: .done, size: 22) } else { Image(systemName: "chevron.right").font(.footnote.bold()).foregroundStyle(look.muted) }
                    }
                    .frame(minHeight: 52).contentShape(Rectangle())
                }
                .buttonStyle(PressStyle()).accessibilityAddTraits(chosen == m ? .isSelected : [])
            }
        }
        .animation(still ? .fade : .move, value: store.browser.macs)
        .animation(still ? .fade : .move, value: chosen)
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .lit(RoundedRectangle(cornerRadius: look.cardCorner))
    }

    private var form: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("The Mac's address").font(.subheadline.weight(.semibold)).foregroundStyle(look.muted).accessibilityHidden(true)
            TextField("", text: $address, prompt: hint("studio.local")).focused($field, equals: .address).accessibilityLabel("The Mac's address")
                .keyboardType(.URL).textContentType(.URL).autocorrectionDisabled().textInputAutocapitalization(.never).modifier(Box()).modifier(Shake(count: noAddress))
            Text("Pairing code").font(.subheadline.weight(.semibold)).foregroundStyle(look.muted).accessibilityHidden(true)
            TextField("", text: $code, prompt: hint("6 digits")).focused($field, equals: .code).accessibilityLabel("Pairing code, 6 digits").keyboardType(.numberPad).font(.title2.monospacedDigit()).modifier(Box()).modifier(Shake(count: noCode))
            Button { store.tick(); submit() } label: { Label("Pair", systemImage: "link") }
                .buttonStyle(MainButtonStyle(ready: MacAddress(typed: address) != nil && PairingLink.code(code) != nil)).id("pair")
        }
    }

    private func hint(_ text: String) -> Text { Text(text).foregroundStyle(look.muted.opacity(0.8)) }

    private struct Box: ViewModifier {
        @Environment(\.look) private var look
        func body(content: Content) -> some View {
            content.padding(.horizontal, 14).frame(minHeight: 50).background(look.well, in: RoundedRectangle(cornerRadius: look.radius))
        }
    }

    private func scanned(_ text: String) {
        guard let link = PairingLink(text) else { return }
        scanning = false
        use(link)
    }

    private func use(_ link: PairingLink) {
        if let cert = link.certificate { pair(link.address, link.code, cert, name(for: link.address), surfaceID: link.surfaceID) }
        else { compare(link.address, link.code) }
    }

    private func submit() {
        // What's missing shakes, and is ready to type in.
        guard let a = MacAddress(typed: address) else { field = .address; noAddress += 1; store.say("Enter the Mac's address"); return }
        guard let c = PairingLink.code(code) else { field = .code; noCode += 1; store.say("Enter the 6 digits of the pairing code"); return }
        field = nil
        compare(a, c)
    }

    private func name(for a: MacAddress) -> String { store.browser.macs.first { $0.address == a }?.name ?? a.host }

    /// Shows the certificate before the code is sent, so another machine on the network can't pass itself off as the Mac.
    private func compare(_ a: MacAddress, _ c: String) {
        run { let cert = try await PairingClient.certificate(of: a); check = Check(address: a, code: c, certificate: cert, name: name(for: a)) }
    }

    private func pair(_ a: MacAddress, _ c: String, _ cert: CertificateFingerprint, _ name: String, surfaceID: String? = nil) {
        run { try await store.pair(a, code: c, certificate: cert, name: name, surfaceID: surfaceID); done?() }
    }

    private func run(_ work: @escaping @MainActor () async throws -> Void) {
        busy = true; problem = nil
        Task { do { try await work() } catch { problem = error.localizedDescription; problems += 1; store.say(error.localizedDescription, urgent: true) }; busy = false }
    }
}

private struct Scanner: View {
    @Environment(\.look) private var look
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(RemoteStore.self) private var store
    /// Whether what the camera reads is a pairing code.
    let isOurs: (String) -> Bool
    let done: (String) -> Void
    let cancel: () -> Void
    @State private var denied = false
    @State private var got = false
    @State private var strangers = 0

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if denied {
                EmptyScreen(art: .phone, title: "The camera is off", text: "Allow the camera for SonicFlow in Settings, or enter the Mac's address.")
            } else {
                CameraView(found: read).ignoresSafeArea()
                // Amber while it looks, green with a check when it has the code. Another app's code makes it shake.
                RoundedRectangle(cornerRadius: look.bodyCorner).strokeBorder(got ? look.success : look.accent, lineWidth: got ? 6 : 4).frame(width: 250, height: 250)
                    .scaleEffect(got && !still ? 0.9 : 1).ended(got ? false : nil, size: 72).modifier(Shake(count: strangers)).accessibilityHidden(true)
                Text(got ? "Got it" : strangers > 0 ? "That isn't a SonicFlow code" : "Point at the QR code on the Mac").font(.headline).padding(.horizontal, 16).padding(.vertical, 12).background(.black.opacity(0.6), in: Capsule()).offset(y: 170)
            }
        }
        .foregroundStyle(.white)
        .overlay(alignment: .topTrailing) { 
            Button(action: cancel) { Text("Cancel").fontWeight(.semibold).padding(.horizontal, 18).frame(minHeight: 44).background(.black.opacity(0.6), in: Capsule()) }
                .buttonStyle(PressStyle()).padding(.horizontal, 16)
        }
        .task { denied = !(await AVCaptureDevice.requestAccess(for: .video)) }
    }

    private func read(_ text: String) {
        guard !got else { return }
        store.tick()
        guard isOurs(text) else {
            withAnimation(.fade) { strangers += 1 }
            store.say("That isn't a SonicFlow code")
            return
        }
        withAnimation(.move) { got = true }
        store.say("Got it")
        Task { try? await Task.sleep(for: .milliseconds(450)); done(text) }
    }
}

private struct CameraView: UIViewRepresentable {
    let found: (String) -> Void
    func makeUIView(context: Context) -> Preview { Preview(found: found) }
    func updateUIView(_ view: Preview, context: Context) {}
    static func dismantleUIView(_ view: Preview, coordinator: ()) { view.stop() }

    final class Preview: UIView, AVCaptureMetadataOutputObjectsDelegate {
        private let session = AVCaptureSession()
        private let queue = DispatchQueue(label: "scanner")
        private let found: (String) -> Void
        private var last = ""
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }

        init(found: @escaping (String) -> Void) {
            self.found = found
            super.init(frame: .zero)
            let output = AVCaptureMetadataOutput()
            guard let camera = AVCaptureDevice.default(for: .video), let input = try? AVCaptureDeviceInput(device: camera),
                  session.canAddInput(input), session.canAddOutput(output) else { return }
            session.addInput(input); session.addOutput(output)
            output.setMetadataObjectsDelegate(self, queue: .main)
            if output.availableMetadataObjectTypes.contains(.qr) { output.metadataObjectTypes = [.qr] }
            let preview = layer as! AVCaptureVideoPreviewLayer
            preview.session = session; preview.videoGravity = .resizeAspectFill
            let s = session
            queue.async { s.startRunning() }
        }
        required init?(coder: NSCoder) { fatalError("Not used") }

        func stop() { let s = session; queue.async { s.stopRunning() } }

        func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput objects: [AVMetadataObject], from connection: AVCaptureConnection) {
            guard let text = objects.compactMap({ ($0 as? AVMetadataMachineReadableCodeObject)?.stringValue }).first, text != last else { return }
            last = text
            found(text)
        }
    }
}

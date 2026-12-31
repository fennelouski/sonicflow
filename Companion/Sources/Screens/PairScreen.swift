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
    /// A certificate to compare by eye, when the QR code didn't vouch for it.
    @State private var check: Check?

    struct Check: Identifiable { var id: String { certificate.hex }; var address: MacAddress; var code: String; var certificate: CertificateFingerprint; var name: String }

    private var hasCamera: Bool { AVCaptureDevice.default(for: .video) != nil }

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                VStack(spacing: 10) {
                    Image(systemName: "square.grid.3x3.square").font(.system(size: 52)).foregroundStyle(look.accent).padding(.top, 36)
                    Text("Pair with your Mac").font(.largeTitle.bold())
                    Text("In SonicFlow on the Mac, open Devices and press Pair.").foregroundStyle(look.muted)
                }
                .multilineTextAlignment(.center)

                if hasCamera { Button { problem = nil; scanning = true } label: { Label("Scan the QR code", systemImage: "qrcode.viewfinder") }.buttonStyle(MainButtonStyle()) }

                nearby

                if typing || !hasCamera { form } else { Button("Enter an address instead") { typing = true }.frame(minHeight: 44) }

                if let problem {
                    Label(problem, systemImage: "exclamationmark.triangle.fill").foregroundStyle(look.error).font(.subheadline).transition(.opacity)
                }
                if done == nil { Button("Look around without a Mac") { store.startDemo() }.frame(minHeight: 44).foregroundStyle(look.muted) }
                else { Button("Cancel") { done?() }.frame(minHeight: 44) }
            }
            .padding(24)
            .frame(maxWidth: 480)
            .frame(maxWidth: .infinity)
            .animation(.fade, value: problem)
        }
        .disabled(busy)
        .overlay { if busy { ProgressView("Pairing…").padding(28).background(look.surface, in: RoundedRectangle(cornerRadius: look.cardCorner)) } }
        .fullScreenCover(isPresented: $scanning) { Scanner { scanned($0) } cancel: { scanning = false } }
        .alert("Is this your Mac?", isPresented: Binding(get: { check != nil }, set: { if !$0 { check = nil } }), presenting: check) { c in
            Button("It matches") { pair(c.address, c.code, c.certificate, c.name) }
            Button("Cancel", role: .cancel) {}
        } message: { c in Text("Compare this with the letters beside the pairing code on the Mac:\n\n\(c.certificate.short)…") }
        .onChange(of: store.openedLink, initial: true) { _, link in if let link { store.openedLink = nil; use(link) } }
        .onAppear { store.browser.start() }
    }

    private var nearby: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack { Text("Macs on this network").font(.headline); Spacer(); if store.browser.macs.isEmpty && !store.browser.blocked { ProgressView() } }.padding(.bottom, 6)
            if store.browser.blocked {
                Text("SonicFlow can't see your network. Turn on Local Network for it in Settings.").font(.subheadline).foregroundStyle(look.muted)
                Button("Open Settings") { if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) } }.frame(minHeight: 44)
            } else if store.browser.macs.isEmpty {
                Text("Looking… The Mac needs Phones and tablets turned on, under Devices.").font(.subheadline).foregroundStyle(look.muted)
            }
            ForEach(store.browser.macs) { m in
                Button { withAnimation(.move) { chosen = m; address = m.address.display; typing = true } } label: {
                    HStack {
                        Image(systemName: "desktopcomputer").foregroundStyle(look.accent)
                        Text(m.name).foregroundStyle(look.text)
                        Spacer()
                        Image(systemName: chosen == m ? "checkmark" : "chevron.right").foregroundStyle(look.muted)
                    }
                    .frame(minHeight: 48).contentShape(Rectangle())
                }
                .buttonStyle(PressStyle())
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .background(look.surface, in: RoundedRectangle(cornerRadius: look.cardCorner))
    }

    private var form: some View {
        VStack(spacing: 12) {
            TextField("Address, such as studio.local", text: $address)
                .keyboardType(.URL).textContentType(.URL).autocorrectionDisabled().textInputAutocapitalization(.never).modifier(Box())
            TextField("6-digit code", text: $code).keyboardType(.numberPad).font(.title2.monospacedDigit()).modifier(Box())
            Button("Pair") { submit() }.buttonStyle(MainButtonStyle()).disabled(MacAddress(typed: address) == nil || PairingLink.code(code) == nil)
        }
    }

    private struct Box: ViewModifier {
        @Environment(\.look) private var look
        func body(content: Content) -> some View {
            content.padding(.horizontal, 14).frame(minHeight: 50).background(look.well, in: RoundedRectangle(cornerRadius: look.cardCorner))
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
        guard let a = MacAddress(typed: address), let c = PairingLink.code(code) else { return }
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
        Task { do { try await work() } catch { problem = error.localizedDescription }; busy = false }
    }
}

private struct Scanner: View {
    @Environment(\.look) private var look
    let found: (String) -> Void
    let cancel: () -> Void
    @State private var denied = false

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if denied {
                ContentUnavailableView("The camera is off", systemImage: "camera.fill", description: Text("Allow the camera for SonicFlow in Settings, or enter the Mac's address."))
            } else {
                CameraView(found: found).ignoresSafeArea()
                RoundedRectangle(cornerRadius: look.bodyCorner).strokeBorder(look.accent, lineWidth: 4).frame(width: 250, height: 250)
                Text("Point at the QR code on the Mac").font(.headline).padding(12).background(.black.opacity(0.6), in: Capsule()).offset(y: 170)
            }
        }
        .foregroundStyle(.white)
        .overlay(alignment: .topTrailing) { Button("Cancel", action: cancel).fontWeight(.semibold).frame(minHeight: 44).padding(.horizontal, 24) }
        .task { denied = !(await AVCaptureDevice.requestAccess(for: .video)) }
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

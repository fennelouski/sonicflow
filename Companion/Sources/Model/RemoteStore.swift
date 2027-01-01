import SwiftUI
import Observation
import Remote
import SurfaceWire

@MainActor @Observable
final class RemoteStore {
    struct Notice: Equatable { var id = UUID(); var text: String; var tone: Tone; var seconds: Double }

    private(set) var macs: [PairedMac] = []
    private(set) var currentID: String?
    private(set) var remote = RemoteState()
    private(set) var status = MacConnection.Status.connecting
    /// Keys that just finished, by KeyID; true when the command failed.
    private(set) var flashes: [String: Bool] = [:]
    /// Commands started from search that haven't ended yet, by KeyID.
    private(set) var running: Set<String> = []
    @ObservationIgnored private var flashIDs: [String: UUID] = [:]
    private(set) var look = Look.standard
    var notice: Notice? { didSet { expireNotice() } }
    var prefs = DevicePreferences() { didSet { if prefs != oldValue { save(prefs, "prefs") } } }
    /// A sheet is over the deck.
    var isCovered = false
    /// Fingers on faders and pads now.
    private var touches = 0
    private(set) var demo: DemoMac?
    /// A pairing link opened from outside the app, waiting for the pairing screen.
    var openedLink: PairingLink?

    let browser = MacBrowser()
    @ObservationIgnored private var connection: MacConnection?
    @ObservationIgnored private var noticeTimer: Task<Void, Never>?
    @ObservationIgnored private var started = false

    var current: PairedMac? { macs.first { $0.id == currentID } }
    var isDemo: Bool { demo != nil }
    /// A connection state to draw in a debug build's pictures.
    private var pretend: MacConnection.Status?
    var state: MacConnection.Status { pretend ?? (isDemo ? .connected : status) }
    var isConnected: Bool { state == .connected }

    init() {
        macs = load("macs") ?? []
        prefs = load("prefs") ?? DevicePreferences()
        currentID = UserDefaults.standard.string(forKey: "current") ?? macs.first?.id
        if current == nil { currentID = macs.first?.id }
        browser.onChange = { [weak self] in self?.noteAddresses($0) }
        #if DEBUG
        // Before the first screen, which would look for Macs and so ask for Local Network.
        if ProcessInfo.processInfo.arguments.contains("-demo") { startDemo() }
        // One screen for a picture: -demo -show session, offline, connecting or wrong. RootView takes the sheets.
        switch Self.shown {
        case "session"?: remote.select(KeyID.surfacePrefix + "demo-session")
        case "faders"?: remote.select(KeyID.surfacePrefix + "demo-faders")
        case "vocal"?: remote.select("demo-vocal")
        case "offline"?: pretend = .offline
        case "connecting"?: pretend = .connecting; remote = RemoteState()
        case "wrong"?: pretend = .wrongCertificate; remote = RemoteState()
        default: break
        }
        #endif
    }

    #if DEBUG
    /// What follows -show in a debug build's arguments.
    static var shown: String? {
        let args = ProcessInfo.processInfo.arguments
        return args.firstIndex(of: "-show").flatMap { $0 + 1 < args.count ? args[$0 + 1] : nil }
    }
    #endif

    // MARK: Connecting

    func start() {
        guard !started else { return }
        started = true
        #if DEBUG
        // For trying the app in a simulator, which has no camera: -pair "https://…#pair=…&cert=…", or -demo.
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "-pair"), i + 1 < args.count, let link = PairingLink(args[i + 1]), let cert = link.certificate {
            Task { do { try await pair(link.address, code: link.code, certificate: cert, name: link.address.host, surfaceID: link.surfaceID) } catch { tell(error.localizedDescription, .failed) } }
        }
        #endif
        if !isDemo { connect() }
    }

    func resume() { if started, !isDemo, connection == nil { connect() } }

    func pause() {
        connection?.stop(); connection = nil
        browser.stop()
        if !isDemo { status = .connecting }
    }

    private func connect() {
        connection?.stop(); connection = nil
        browser.start()
        guard let mac = current else { return }
        guard let token = Keychain.token(for: mac.id) else { forget(mac, because: "Pair with \(mac.name) again."); return }
        status = .connecting
        let c = MacConnection(mac: mac, token: token, onEvent: { [weak self] in self?.receive($0) }, onStatus: { [weak self] in self?.turned($0) },
                              onCertificate: { [weak self] in self?.renewed(mac.id, $0) })
        connection = c
        c.start()
    }

    /// Said aloud too, since the mark beside the Mac's name is easy to miss with VoiceOver.
    private func turned(_ now: MacConnection.Status) {
        if now == .connected, status != .connected { say("Connected to the Mac") }
        if now != .connected, status == .connected { say("The Mac went offline", urgent: true) }
        status = now
        if now != .connected { running = [] }
    }

    func use(_ mac: PairedMac) {
        demo = nil
        if mac.id != currentID { remote = RemoteState(selected: UserDefaults.standard.string(forKey: "deck." + mac.id)) }
        currentID = mac.id
        UserDefaults.standard.set(mac.id, forKey: "current")
        connect()
    }

    /// Pairs, saves the Mac and connects to it.
    func pair(_ address: MacAddress, code: String, certificate: CertificateFingerprint, name: String, surfaceID: String? = nil) async throws {
        let (token, key) = try await PairingClient.pair(address, code: code, certificate: certificate, deviceName: UIDevice.current.name)
        guard Keychain.save(token, for: key.hex) else { throw PairingError.refused("Couldn't save the pairing on this device. Try again.") }
        let mac = PairedMac(name: name, address: address, certificate: certificate, key: key)
        macs.removeAll { $0.id == mac.id }
        macs.append(mac)
        save(macs, "macs")
        if let surfaceID { UserDefaults.standard.set(KeyID.surfacePrefix + surfaceID, forKey: "deck." + mac.id) }
        currentID = nil
        use(mac)
        tell("Paired with \(name)", .done)
        buzz(.success)
    }

    func forget(_ mac: PairedMac, because reason: String? = nil) {
        Keychain.remove(mac.id)
        macs.removeAll { $0.id == mac.id }
        save(macs, "macs")
        if currentID == mac.id {
            connection?.stop(); connection = nil
            remote = RemoteState()
            currentID = nil
            if let next = macs.first { use(next) }
        }
        if let reason { tell(reason, .failed) }
    }

    func open(_ url: URL) { openedLink = PairingLink(url.absoluteString) }

    /// The Mac renewed its certificate and kept its key.
    private func renewed(_ id: String, _ certificate: CertificateFingerprint) {
        guard let i = macs.firstIndex(where: { $0.id == id }) else { return }
        macs[i].certificate = certificate
        save(macs, "macs")
    }

    /// A paired Mac that moved to another address is still the same Mac: its certificate says so, and the connection
    /// checks its key.
    private func noteAddresses(_ found: [DiscoveredMac]) {
        for f in found {
            guard let i = macs.firstIndex(where: { $0.certificate == f.certificate }), macs[i].address != f.address else { continue }
            macs[i].address = f.address
            save(macs, "macs")
            if macs[i].id == currentID, status != .connected, !isDemo { connect() }
        }
    }

    // MARK: Demo

    func startDemo() {
        connection?.stop(); connection = nil
        browser.stop()
        let d = DemoMac()
        demo = d
        remote = RemoteState()
        receive(.welcome(d.snapshot))
    }

    func endDemo() {
        demo = nil
        remote = RemoteState()
        look = .standard
        if let current { use(current) }
    }

    // MARK: Talking to the Mac

    /// Sends now or not at all.
    /// `from` is the key that asked, by KeyID, which shakes when nothing could be sent.
    @discardableResult func send(_ request: RemoteRequest, from key: String? = nil) -> Bool {
        if demo != nil, isConnected {
            let events = demo!.answer(request)
            events.forEach(receive)
            return true
        }
        if connection?.send(request) == true { return true }
        refuse(key)
        return false
    }

    /// Nothing could be sent. Short, since the message lies over the lowest keys and the mark by the Mac's name says it too.
    func refuse(_ key: String? = nil) {
        if let key { flash(key, true) }
        tell("Not connected to the Mac. Nothing was sent.", .failed, for: 3)
        buzz(.error)
    }

    /// Runs a search result. Its row shows that it runs, and how it ended.
    func run(_ hit: SearchHit) {
        let key = KeyID.command(hit.id)
        tick()
        if isConnected { running.insert(key); say("Running \(hit.title)") }
        guard send(.run(commandID: hit.id), from: key) else { running.remove(key); return }
        // The Mac may never say how it ended, such as when it quits.
        Task { try? await Task.sleep(for: .seconds(60)); running.remove(key) }
    }

    private func receive(_ event: RemoteEvent) {
        for effect in remote.receive(event, busy: touches > 0 || isCovered) {
            switch effect {
            case .flash(let key, let failed): flash(key, failed)
            case .notice(let text, let failed): tell(text, failed ? .failed : .note); if failed { buzz(.error); running = [] }
            case .forget(let why): if let current { forget(current, because: why) }
            }
        }
        if case .welcome = event { rename() }
        if let theme = remote.snapshot?.theme {
            let next = Look(theme: theme)
            if next != look { look = next }
        }
        rememberDeck()
    }

    func select(_ id: String) { remote.select(id); tick(); rememberDeck() }

    var query: String {
        get { remote.searchQuery }
        set {
            remote.searchQuery = newValue
            if newValue.isEmpty { remote.clearSearch() } else if isConnected { send(.search(newValue)) }
        }
    }

    func touchBegan() { touches += 1; tick() }
    func touchEnded() { touches = max(0, touches - 1) }

    private func rename() {
        guard !isDemo, let s = remote.snapshot, let i = macs.firstIndex(where: { $0.id == currentID }) else { return }
        let name = s.room ?? s.macName
        if macs[i].name != name { macs[i].name = name; save(macs, "macs") }
    }

    private func rememberDeck() {
        if !isDemo, let id = currentID, let deck = remote.selected { UserDefaults.standard.set(deck, forKey: "deck." + id) }
    }

    // MARK: Answering a touch

    private func flash(_ key: String, _ failed: Bool) {
        let id = UUID()
        flashIDs[key] = id
        running.remove(key)
        withAnimation(.move) { flashes[key] = failed }
        // The message says a failure aloud.
        if !failed { say("Done") }
        // A failure stays a little longer.
        Task {
            try? await Task.sleep(for: .milliseconds(failed ? 1300 : 750))
            // A newer end on the same key has its own time.
            if flashIDs[key] == id { withAnimation(.fade) { flashes[key] = nil } }
        }
    }

    func tell(_ text: String, _ tone: Tone, for seconds: Double? = nil) { notice = Notice(text: text, tone: tone, seconds: seconds ?? (tone == .failed ? 6 : 2.5)); say(text, urgent: tone == .failed) }

    /// For VoiceOver. Nothing happens when it's off.
    func say(_ text: String, urgent: Bool = false) {
        var words = AttributedString(text)
        words.accessibilitySpeechAnnouncementPriority = urgent ? .high : .default
        AccessibilityNotification.Announcement(words).post()
    }

    private func expireNotice() {
        noticeTimer?.cancel()
        guard let shown = notice else { return }
        noticeTimer = Task { try? await Task.sleep(for: .seconds(shown.seconds)); if !Task.isCancelled { notice = nil } }
    }

    func tick() { if prefs.haptics { UIImpactFeedbackGenerator(style: .medium).impactOccurred() } }
    private func buzz(_ kind: UINotificationFeedbackGenerator.FeedbackType) { if prefs.haptics { UINotificationFeedbackGenerator().notificationOccurred(kind) } }

    // MARK: Storage

    private func save(_ value: some Encodable, _ key: String) { UserDefaults.standard.set(try? JSONEncoder().encode(value), forKey: key) }
    private func load<T: Decodable>(_ key: String) -> T? { UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode(T.self, from: $0) } }
}

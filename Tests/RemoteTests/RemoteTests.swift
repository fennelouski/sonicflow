import XCTest
import Engine
import SurfaceWire
@testable import Remote
@testable import Server

final class RemoteTests: XCTestCase {
    let cert = String(repeating: "AB12", count: 16)

    // MARK: Addresses and pairing links

    func testTypedAddresses() {
        XCTAssertEqual(MacAddress(typed: " studio.local "), MacAddress(host: "studio.local", port: 8443))
        XCTAssertEqual(MacAddress(typed: "192.168.1.20:9000"), MacAddress(host: "192.168.1.20", port: 9000))
        XCTAssertEqual(MacAddress(typed: "https://studio.local:8443/")?.host, "studio.local")
        for bad in ["", "http://studio.local:8443", "studio local", "studio.local:99999", "https://me:pw@studio.local", "https://"] {
            XCTAssertNil(MacAddress(typed: bad), bad)
        }
        XCTAssertEqual(MacAddress(host: "studio.local").url(scheme: "wss", path: "/ws")?.absoluteString, "wss://studio.local:8443/ws")
    }

    func testPairingLinks() throws {
        let link = try XCTUnwrap(PairingLink("https://studio.local:8443/#pair=123456&surface=mix%20one&cert=\(cert)"))
        XCTAssertEqual(link.code, "123456")
        XCTAssertEqual(link.certificate?.hex, cert)
        XCTAssertEqual(link.surfaceID, "mix one")
        XCTAssertNil(try XCTUnwrap(PairingLink("https://studio.local:8443/#pair=123456")).certificate, "an older Mac's code")
        for bad in ["https://studio.local:8443/", "https://studio.local/#pair=12345", "https://studio.local/#surface=x",
                    "http://studio.local/#pair=123456", "https://studio.local/#pair=123456&cert=AB", "123456"] {
            XCTAssertNil(PairingLink(bad), bad)
        }
        XCTAssertEqual(PairingLink.code("123 456"), "123456")
        XCTAssertNil(PairingLink.code("12345x"))
    }

    func testFingerprintMatchesTheMacs() {
        let der = Data("a certificate".utf8)
        // SelfSignedIdentity makes its fingerprint this way.
        let mac = SHA256.hex(der).uppercased()
        XCTAssertEqual(CertificateFingerprint(mac)?.hex, mac)
        XCTAssertEqual(CertificateFingerprint(digest: stride(from: 0, to: 64, by: 2).map { i in
            let a = mac.index(mac.startIndex, offsetBy: i); return UInt8(mac[a..<mac.index(a, offsetBy: 2)], radix: 16)!
        }).hex, mac)
    }

    func testDiscoveredMac() {
        let m = DiscoveredMac(name: "Studio", record: ["host": "studio.local", "port": "8443", "cert": cert])
        XCTAssertEqual(m?.address, MacAddress(host: "studio.local"))
        XCTAssertEqual(m?.id, cert)
        XCTAssertNil(DiscoveredMac(name: "Studio", record: ["host": "studio.local"]))
    }

    // MARK: Tabs

    func snapshot(working: String? = nil) -> SurfaceSnapshot {
        SurfaceSnapshot(macName: "Mac", decks: [
            .init(id: "A", name: "Tracking", rows: 1, columns: 1, buttons: [], app: "pt", appName: "Pro Tools"),
            .init(id: "B", name: "Logic", rows: 1, columns: 1, buttons: [], app: "logic", appName: "Logic Pro"),
            .init(id: "C", name: "Any", rows: 1, columns: 1, buttons: []),
            .init(id: "A1", name: "Sub", rows: 1, columns: 1, parentID: "A", buttons: []),
        ], activeDeckID: "A", surfaces: [.init(id: "S", name: "Faders", width: 10, height: 10, items: [])], workingApp: working)
    }

    func testTabsFollowTheAppInUseAndThisDevicesChoices() {
        var prefs = DevicePreferences()
        XCTAssertEqual(DeckTabs.split(snapshot(), prefs, selected: nil).tabs.map(\.id), ["A", "B", "C", "surface:S"])
        let pt = DeckTabs.split(snapshot(working: "pt"), prefs, selected: nil)
        XCTAssertEqual(pt.tabs.map(\.id), ["A", "C", "surface:S"])
        XCTAssertEqual(pt.more.map(\.id), ["B"])
        prefs.order = ["surface:S", "C"]; prefs.hidden = ["A"]
        XCTAssertEqual(DeckTabs.split(snapshot(), prefs, selected: nil).tabs.map(\.id), ["surface:S", "C", "B"])
        XCTAssertEqual(DeckTabs.split(snapshot(), prefs, selected: nil).more.map(\.id), ["A"], "a hidden deck can still be reached")
        XCTAssertTrue(DeckTabs.split(snapshot(), prefs, selected: "A").tabs.contains { $0.id == "A" })
    }

    // MARK: State

    func testStateFollowsTheMac() {
        var s = RemoteState(selected: "gone")
        _ = s.receive(.welcome(snapshot()))
        XCTAssertEqual(s.deck?.id, "A", "a deck that's gone falls back to the active one")
        XCTAssertFalse(s.select("nope"))
        _ = s.receive(.showDeck(id: "B", follow: true), busy: true)
        XCTAssertEqual(s.selected, "A", "no switching under a finger")
        _ = s.receive(.showDeck(id: "B", follow: true))
        XCTAssertEqual(s.selected, "B")
        s.select("surface:S")
        XCTAssertEqual(s.surface?.name, "Faders")
        _ = s.receive(.showDeck(id: "A", follow: true))
        XCTAssertEqual(s.selected, "surface:S", "a surface stays when the front app changes")
        _ = s.receive(.showDeck(id: "A", follow: false))
        XCTAssertEqual(s.selected, "A", "a Show deck step always switches")
        s.searchQuery = "bou"
        _ = s.receive(.searchResults(query: "b", hits: [.init(id: "1", title: "x", subtitle: "")]))
        XCTAssertTrue(s.searchHits.isEmpty, "late answers are dropped")
        XCTAssertEqual(s.receive(.runFinished(.init(name: "Bounce", failed: true, message: "No session", key: "A:0"))),
                       [.flash(key: "A:0", failed: true), .notice("Bounce: No session", failed: true)])
    }

    func testBackoff() {
        var b = Backoff()
        XCTAssertEqual((0..<7).map { _ in b.next() }, [0.5, 1, 2, 4, 8, 10, 10])
        b.reset(); XCTAssertEqual(b.next(), 0.5)
    }

    // MARK: Controls

    func testFaders() {
        var jump = FaderDrag(mode: .jump, value: 0.2)
        XCTAssertTrue(jump.move(to: 1.4)); XCTAssertEqual(jump.value, 1)
        var drag = FaderDrag(mode: .drag, value: 0.2)
        XCTAssertFalse(drag.move(to: 0.9)); XCTAssertEqual(drag.value, 0.2, "a touch never makes it jump")
        XCTAssertTrue(drag.move(to: 1.0)); XCTAssertEqual(drag.value, 0.3, accuracy: 1e-9)
        var rel = FaderDrag(mode: .relative, value: 0)
        _ = rel.move(to: 0.1); _ = rel.move(to: 0.35)
        XCTAssertEqual(rel.total, 0.25, accuracy: 1e-9)
        rel.end(); XCTAssertEqual(rel.value, 0.5); XCTAssertEqual(rel.total, 0)
        XCTAssertEqual(["percent", "midi", "decibels", "pan"].map { FaderText.text($0, 0.75) }, ["75%", "95", "0.0 dB", "R50"])
        XCTAssertEqual(FaderText.text("decibels", 1), "+6.0 dB"); XCTAssertEqual(FaderText.text("decibels", 0), "−∞ dB")
        XCTAssertEqual(FaderText.moved(-0.12), "−12")
    }

    func testFieldText() {
        XCTAssertEqual(FieldText.clean("0102a0", keyboard: "timecode"), "01:02:0")
        XCTAssertEqual(FieldText.clean("0102030405", keyboard: "timecode"), "01:02:03:04")
        XCTAssertEqual(FieldText.clean("-1.5x", keyboard: "number"), "-1.5")
    }

    // MARK: Against the Mac's own server

    /// Pairs and sends every request through the real server, so the app and the Mac can't drift apart.
    func testEveryRequestReachesTheMac() throws {
        let pairing = PairingStore(url: nil)
        let backend = RecordingBackend(snapshot(working: "pt"))
        let server = SurfaceServer(pairing: pairing, webRoot: FileManager.default.temporaryDirectory)
        server.backend = backend
        let (_, token) = try pairing.pair(code: pairing.startPairing(), deviceName: "Phone")
        let requests: [RemoteRequest] = [
            .hello(token: token), .press(deckID: "A", position: 2), .pressItem(surfaceID: "S", itemID: "k"),
            .fader(surfaceID: "S", itemID: "f", value: 0.12345), .nudge(surfaceID: "S", itemID: "r", delta: -0.5),
            .faderRelease(surfaceID: "S", itemID: "r", total: 0.25), .faderRelease(surfaceID: "S", itemID: "f", total: nil),
            .xy(surfaceID: "S", itemID: "p", x: 0.1, y: 0.9), .text(surfaceID: "S", itemID: "t", text: "Bar \"12\""),
            .row(surfaceID: "S", itemID: "l", row: 3), .preset(surfaceID: "S", name: "Insert B"), .run(commandID: "C1"),
            .transport(.rtz), .transport(.play), .transport(.stop), .transport(.record), .search("bou"), .ping(7),
        ]
        var incoming = Data("GET /ws HTTP/1.1\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Key: x\r\n\r\n".utf8)
        for r in requests { incoming.append(WebSocket.encode(.init(opcode: .text, payload: Data(try r.encoded().utf8)), mask: [1, 2, 3, 4])) }
        let stream = MemoryStream(incoming)
        server.handle(stream)

        XCTAssertEqual(backend.log, [
            "press A 2", "item S k", "fader S f 0.123", "nudge S r -0.5", "release S r 0.25", "release S f nil", "xy S p 0.1 0.9",
            "text S t Bar \"12\"", "row S l 3", "preset S Insert B", "run C1", "transport rtz", "transport play", "transport stop", "transport record",
        ])
        var out = stream.written
        let head = try XCTUnwrap(out.firstRange(of: Data("\r\n\r\n".utf8)))
        out = Data(out[head.upperBound...])
        var events: [RemoteEvent] = []
        while let (f, used) = try WebSocket.decode(out) { out = Data(out.dropFirst(used)); events.append(try RemoteEvent(f.payload)) }
        XCTAssertEqual(events, [.welcome(backend.shot), .searchResults(query: "bou", hits: [.init(id: "C1", title: "Batch bounce", subtitle: "Pro Tools")]), .pong])
    }

    func testTheDemoAnswersLikeAMac() {
        var demo = DemoMac(), s = RemoteState()
        _ = s.receive(.welcome(demo.snapshot))
        for e in demo.answer(.press(deckID: "demo-mix", position: 1)) { _ = s.receive(e) }
        XCTAssertEqual(s.deck?.buttons[1].active, true)
        XCTAssertTrue(s.select("surface:demo-faders"))
        for e in demo.answer(.fader(surfaceID: "demo-faders", itemID: "f1", value: 0.1)) { _ = s.receive(e) }
        XCTAssertEqual(s.surface?.items.first?.value, 0.1)

        // Everything a person can press in the demo answers, so each control shows how it ended.
        XCTAssertEqual(s.receive(demo.answer(.transport(.play))[0]), [.flash(key: "transport:play", failed: false)])
        XCTAssertEqual(s.receive(demo.answer(.run(commandID: "demo-mix 0"))[0]), [.flash(key: "command:demo-mix 0", failed: false)])
        XCTAssertTrue(s.select("surface:demo-session"))
        XCTAssertEqual(demo.answer(.row(surfaceID: "demo-session", itemID: "song", row: 4)).flatMap { s.receive($0) }, [.flash(key: "surface:demo-session:song:4", failed: false)])
        XCTAssertEqual(s.surface?.items.first { $0.id == "song" }?.rows?.map(\.selected), [nil, nil, nil, nil, true, nil])
        _ = demo.answer(.preset(surfaceID: "demo-session", name: "Film")).map { s.receive($0) }
        XCTAssertEqual(s.surface?.preset, "Film")
        // Its tiles have the colors a Mac would send.
        for (name, colors) in demo.snapshot.iconTiles ?? [:] { XCTAssertEqual(colors, [SymbolHue.of(name).top, SymbolHue.of(name).bottom], name) }
    }

    func testTheMacSaysWhatEnded() throws {
        func key(_ json: String) throws -> String? { if case .runFinished(let r) = try RemoteEvent(Data(json.utf8)) { return r.key }; return nil }
        XCTAssertEqual(try key(#"{"type":"runFinished","name":"Play","status":"passed","transport":"play"}"#), "transport:play")
        XCTAssertEqual(try key(#"{"type":"runFinished","name":"Go","status":"passed","surfaceID":"s","itemID":"i","row":2}"#), "surface:s:i:2")
        XCTAssertEqual(try key(#"{"type":"runFinished","name":"Go","status":"failed","commandID":"c"}"#), "command:c")
    }

    func testAnUnpairedDeviceIsTold() throws {
        let server = SurfaceServer(pairing: PairingStore(url: nil), webRoot: FileManager.default.temporaryDirectory)
        var e = RemoteState()
        let message = Data(#"{"type":"error","code":"unpaired","message":"This device was removed on the Mac."}"#.utf8)
        XCTAssertEqual(e.receive(try RemoteEvent(message)), [.forget("This device was removed on the Mac.")])
        XCTAssertEqual(try RemoteEvent(Data(#"{"type":"somethingNew"}"#.utf8)), .unknown)
        XCTAssertNil(server.backend)
    }
}

final class MemoryStream: ByteStream, @unchecked Sendable {
    let peerAddress = "127.0.0.1"
    private var input: Data?
    var written = Data()
    init(_ d: Data) { input = d }
    func read() -> Data? { defer { input = nil }; return input }
    func write(_ data: Data) { written.append(data) }
    func close() {}
}

final class RecordingBackend: SurfaceBackend, @unchecked Sendable {
    let shot: SurfaceSnapshot
    var log: [String] = []
    init(_ s: SurfaceSnapshot) { shot = s }
    func snapshot() -> SurfaceSnapshot { shot }
    func press(deckID: String, position: Int, device: PairedDevice) { log.append("press \(deckID) \(position)") }
    func run(commandID: String, device: PairedDevice) { log.append("run \(commandID)") }
    func transport(_ action: String, device: PairedDevice) { log.append("transport \(action)") }
    func search(_ query: String) -> [SearchResult] { [SearchResult(kind: .command, id: "C1", title: "Batch bounce", subtitle: "Pro Tools", score: 1)] }
    func pressItem(surfaceID: String, itemID: String, device: PairedDevice) { log.append("item \(surfaceID) \(itemID)") }
    func moveFader(surfaceID: String, itemID: String, value: Double, device: PairedDevice) { log.append("fader \(surfaceID) \(itemID) \(value)") }
    func nudgeFader(surfaceID: String, itemID: String, delta: Double, device: PairedDevice) { log.append("nudge \(surfaceID) \(itemID) \(delta)") }
    func releaseFader(surfaceID: String, itemID: String, total: Double?, device: PairedDevice) { log.append("release \(surfaceID) \(itemID) \(total.map { "\($0)" } ?? "nil")") }
    func submitText(surfaceID: String, itemID: String, text: String, device: PairedDevice) { log.append("text \(surfaceID) \(itemID) \(text)") }
    func pickRow(surfaceID: String, itemID: String, row: Int, device: PairedDevice) { log.append("row \(surfaceID) \(itemID) \(row)") }
    func moveXY(surfaceID: String, itemID: String, x: Double, y: Double, device: PairedDevice) { log.append("xy \(surfaceID) \(itemID) \(x) \(y)") }
    func choosePreset(surfaceID: String, name: String, device: PairedDevice) { log.append("preset \(surfaceID) \(name)") }
}

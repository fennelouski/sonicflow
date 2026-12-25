import XCTest
import Engine
@testable import Server
#if canImport(Glibc)
import Glibc
#else
import Darwin
#endif

final class FakeBackend: SurfaceBackend, @unchecked Sendable {
    var presses: [(String, Int, String)] = []
    var runs: [String] = []
    let lock = NSLock()
    func snapshot() -> SurfaceSnapshot {
        SurfaceSnapshot(macName: "Room A Mac", room: "Room A", decks: [
            .init(id: "MIX", name: "Mixing", rows: 4, columns: 3, buttons: [.init(position: 0, label: "Print mix", color: "#F2A93B")]),
        ])
    }
    func press(deckID: String, position: Int, device: PairedDevice) { lock.lock(); presses.append((deckID, position, device.name)); lock.unlock() }
    func run(commandID: String, device: PairedDevice) { lock.lock(); runs.append(commandID); lock.unlock() }
    func transport(_ action: String, device: PairedDevice) {}
    func search(_ query: String) -> [SearchResult] { [SearchResult(kind: .command, id: "C1", title: "Batch bounce", subtitle: "Pro Tools", score: 1)] }
}

final class ServerTests: XCTestCase {
    func testWebSocketAcceptKeyMatchesRFC() {
        XCTAssertEqual(WebSocket.acceptKey(for: "dGhlIHNhbXBsZSBub25jZQ=="), "s3pPLMBiTxaQ9kYGzzhZRbK+xOo=")
    }

    func testFrameRoundTrip() throws {
        for size in [5, 300, 70_000] {
            let payload = Data((0..<size).map { UInt8($0 % 256) })
            let masked = WebSocket.encode(.init(opcode: .binary, payload: payload), mask: [1, 2, 3, 4])
            let (frame, used) = try XCTUnwrap(WebSocket.decode(masked))
            XCTAssertEqual(used, masked.count)
            XCTAssertEqual(frame.payload, payload)
            XCTAssertNil(try WebSocket.decode(masked.prefix(masked.count - 1)), "partial frames wait for more bytes")
        }
    }

    func testHTTPParsing() throws {
        let raw = "POST /api/pair?x=1&name=My+iPad HTTP/1.1\r\nHost: a\r\nContent-Length: 4\r\nAuthorization: Bearer abc\r\n\r\nbody"
        let (req, used) = try XCTUnwrap(HTTPRequest.parse(Data(raw.utf8)))
        XCTAssertEqual(req.method, "POST")
        XCTAssertEqual(req.path, "/api/pair")
        XCTAssertEqual(req.query["name"], "My iPad")
        XCTAssertEqual(req.bearerToken, "abc")
        XCTAssertEqual(String(decoding: req.body, as: UTF8.self), "body")
        XCTAssertEqual(used, raw.utf8.count)
        XCTAssertNil(try HTTPRequest.parse(Data("GET / HTTP/1.1\r\nContent-Length: 10\r\n\r\nabc".utf8)))
    }

    func testLocalOnly() {
        for a in ["127.0.0.1", "192.168.1.20", "10.0.0.5", "172.20.1.1", "169.254.3.3", "::1", "fe80::1", "::ffff:192.168.0.2"] {
            XCTAssertTrue(LocalNetwork.isLocal(a), a)
        }
        for a in ["8.8.8.8", "172.32.0.1", "100.64.0.1", "2001:db8::1"] { XCTAssertFalse(LocalNetwork.isLocal(a), a) }
    }

    func testPairingFlow() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString)/devices.json")
        let store = PairingStore(url: file)
        XCTAssertThrowsError(try store.pair(code: "123456", deviceName: "x")) { XCTAssertEqual($0 as? PairingStore.PairError, .noPairingInProgress) }
        let code = store.startPairing()
        XCTAssertEqual(code.count, 6)
        let wrong = code == "000000" ? "111111" : "000000"
        XCTAssertThrowsError(try store.pair(code: wrong, deviceName: "x")) { XCTAssertEqual($0 as? PairingStore.PairError, .wrongCode) }
        let (device, token) = try store.pair(code: code, deviceName: "Sam's iPad")
        XCTAssertEqual(store.device(forToken: token)?.id, device.id)
        XCTAssertNil(store.device(forToken: "nope"))
        XCTAssertThrowsError(try store.pair(code: code, deviceName: "again"), "codes are single use")
        XCTAssertFalse(String(decoding: try Data(contentsOf: file), as: UTF8.self).contains(token), "only the hash is stored")
        XCTAssertEqual(PairingStore(url: file).devices.count, 1)
        store.revoke(device.id)
        XCTAssertNil(store.device(forToken: token))
    }

    func testPairingCodeExpiresAndLocksOut() {
        let store = PairingStore(url: nil)
        let now = Date()
        let code = store.startPairing(now: now)
        XCTAssertThrowsError(try store.pair(code: code, deviceName: "x", now: now.addingTimeInterval(601))) { XCTAssertEqual($0 as? PairingStore.PairError, .expired) }
        let code2 = store.startPairing()
        let bad = code2 == "999999" ? "888888" : "999999"
        for _ in 0..<4 { _ = try? store.pair(code: bad, deviceName: "x") }
        XCTAssertThrowsError(try store.pair(code: bad, deviceName: "x")) { XCTAssertEqual($0 as? PairingStore.PairError, .tooManyAttempts) }
        XCTAssertThrowsError(try store.pair(code: code2, deviceName: "x"), "locked out after five wrong codes")
    }

    func testRoutesRequireAToken() {
        let server = SurfaceServer(pairing: PairingStore(url: nil), webRoot: FileManager.default.temporaryDirectory)
        let backend = FakeBackend()
        server.backend = backend
        let r = server.respond(HTTPRequest(method: "GET", path: "/api/state", query: [:], headers: [:], body: Data()))
        XCTAssertEqual(r.status, 401)
        let e = server.respond(HTTPRequest(method: "DELETE", path: "/api/commands", query: [:], headers: [:], body: Data()))
        XCTAssertEqual(e.status, 405, "surfaces can't edit")
        XCTAssertEqual(server.staticFile("/../../etc/passwd").status, 404)
    }

    /// Pairs over HTTP, then drives the WebSocket the way the phone surface does.
    func testEndToEndOverSockets() throws {
        let web = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: web, withIntermediateDirectories: true)
        try "<html>surface</html>".write(to: web.appendingPathComponent("index.html"), atomically: true, encoding: .utf8)
        let pairing = PairingStore(url: nil)
        let server = SurfaceServer(pairing: pairing, webRoot: web)
        let backend = FakeBackend()
        server.backend = backend
        let seen = Locked<[[String]]>([])
        server.onConnectedDevicesChanged = { names in seen.mutate { $0.append(names) } }
        let touched = Locked<[Int]>([])
        server.onInput = { touched.mutate { $0.append(1) } }
        let listener = SocketListener(port: 0) { server.handle($0) }
        try listener.start(bindAddress: "127.0.0.1")
        defer { listener.stop() }
        let port = listener.boundPort

        XCTAssertTrue(try http(port, "GET / HTTP/1.1\r\nHost: x\r\n\r\n").contains("surface"))

        let code = pairing.startPairing()
        let body = #"{"code":"\#(code)","name":"Test phone"}"#
        let resp = try http(port, "POST /api/pair HTTP/1.1\r\nHost: x\r\nContent-Length: \(body.utf8.count)\r\n\r\n\(body)")
        let json = try JSONValue.decode(String(resp[resp.range(of: "\r\n\r\n")!.upperBound...]))
        let token = try XCTUnwrap(json["token"]?.stringValue)

        let ws = try TestSocket(port: port)
        ws.send("GET /ws HTTP/1.1\r\nHost: x\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==\r\nSec-WebSocket-Version: 13\r\n\r\n")
        XCTAssertTrue(ws.readUntil("\r\n\r\n").contains("101 Switching Protocols"))
        ws.sendFrame(#"{"type":"hello","token":"\#(token)"}"#)
        let welcome = try XCTUnwrap(ws.readFrame())
        XCTAssertEqual(welcome["type"], "welcome")
        XCTAssertEqual(welcome["snapshot"]?["decks"]?.arrayValue?.first?["name"], "Mixing")
        XCTAssertEqual(seen.value, [["Test phone"]], "connecting a paired phone is reported for device triggers")

        ws.sendFrame(#"{"type":"press","deckID":"MIX","position":0}"#)
        ws.sendFrame(#"{"type":"search","query":"bounce"}"#)
        let results = try XCTUnwrap(ws.readFrame())
        XCTAssertEqual(results["results"]?.arrayValue?.first?["title"], "Batch bounce")
        backend.lock.lock(); let presses = backend.presses; backend.lock.unlock()
        XCTAssertEqual(presses.first?.0, "MIX")
        XCTAssertEqual(presses.first?.2, "Test phone")
        XCTAssertEqual(touched.value.count, 1, "the press blinks the Mac's Phone light; the search doesn't")

        server.broadcast(event: ["type": "runFinished", "name": "Print mix", "status": "passed"])
        XCTAssertEqual(try XCTUnwrap(ws.readFrame())["type"], "runFinished")
    }

    func testUnpairedSocketIsRejected() throws {
        let server = SurfaceServer(pairing: PairingStore(url: nil), webRoot: FileManager.default.temporaryDirectory)
        let backend = FakeBackend()  // The server only holds it weakly.
        server.backend = backend
        let listener = SocketListener(port: 0) { server.handle($0) }
        try listener.start(bindAddress: "127.0.0.1")
        defer { listener.stop() }
        let ws = try TestSocket(port: listener.boundPort)
        ws.send("GET /ws HTTP/1.1\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Key: x\r\n\r\n")
        _ = ws.readUntil("\r\n\r\n")
        ws.sendFrame(#"{"type":"hello","token":"forged"}"#)
        XCTAssertEqual(try XCTUnwrap(ws.readFrame())["code"], "unpaired")
    }

    // MARK: Helpers

    func http(_ port: UInt16, _ request: String) throws -> String {
        let s = try TestSocket(port: port)
        s.send(request)
        return s.readAll()
    }
}

final class TestSocket {
    let fd: Int32
    var buffer = Data()
    init(port: UInt16) throws {
        #if canImport(Glibc)
        fd = socket(AF_INET, Int32(SOCK_STREAM.rawValue), 0)
        #else
        fd = socket(AF_INET, SOCK_STREAM, 0)
        #endif
        var addr = sockaddr_in()
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = port.bigEndian
        inet_pton(AF_INET, "127.0.0.1", &addr.sin_addr)
        let r = withUnsafePointer(to: &addr) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { connect(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) } }
        if r != 0 { throw ServerError.closed }
        var tv = timeval(tv_sec: 3, tv_usec: 0)
        setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))
    }
    deinit { close(fd) }
    func send(_ s: String) { sendData(Data(s.utf8)) }
    func sendData(_ d: Data) { _ = d.withUnsafeBytes { Darwinless.send(fd, $0.baseAddress, d.count) } }
    func sendFrame(_ text: String) { sendData(WebSocket.encode(.init(opcode: .text, payload: Data(text.utf8)), mask: [9, 8, 7, 6])) }
    func fill() -> Bool {
        var buf = [UInt8](repeating: 0, count: 65536)
        let n = recv(fd, &buf, buf.count, 0)
        if n <= 0 { return false }
        buffer.append(contentsOf: buf[0..<n]); return true
    }
    func readUntil(_ marker: String) -> String {
        while buffer.firstRange(of: Data(marker.utf8)) == nil { if !fill() { break } }
        guard let r = buffer.firstRange(of: Data(marker.utf8)) else { return "" }
        let s = String(decoding: buffer[..<r.upperBound], as: UTF8.self)
        buffer.removeSubrange(..<r.upperBound)
        return s
    }
    func readAll() -> String { while fill() {}; return String(decoding: buffer, as: UTF8.self) }
    func readFrame() throws -> JSONValue? {
        while true {
            if let (f, used) = try WebSocket.decode(buffer) {
                buffer.removeFirst(used)
                return try JSONValue.decode(f.payload)
            }
            if !fill() { return nil }
        }
    }
}

enum Darwinless {
    static func send(_ fd: Int32, _ p: UnsafeRawPointer?, _ n: Int) -> Int {
        #if canImport(Glibc)
        return Glibc.send(fd, p, n, Int32(MSG_NOSIGNAL))
        #else
        return Darwin.send(fd, p, n, 0)
        #endif
    }
}
final class Locked<T>: @unchecked Sendable {
    private var v: T
    private let lock = NSLock()
    init(_ v: T) { self.v = v }
    var value: T { lock.lock(); defer { lock.unlock() }; return v }
    func mutate(_ f: (inout T) -> Void) { lock.lock(); f(&v); lock.unlock() }
}

final class LocalPairingTests: XCTestCase {
    func testTheMacPairsItselfWithoutTouchingAPhonesCode() throws {
        let store = PairingStore(url: nil)
        let code = store.startPairing()
        let (mac, token) = store.pairLocal()
        XCTAssertEqual(mac.name, "This Mac")
        XCTAssertEqual(store.device(forToken: token)?.id, mac.id)
        XCTAssertEqual(store.currentCode?.code, code, "a phone pairing at the same time still can")
        XCTAssertNoThrow(try store.pair(code: code, deviceName: "Phone"))
        XCTAssertEqual(store.devices.count, 2)
    }
}

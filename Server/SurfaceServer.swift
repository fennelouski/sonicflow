import Foundation
import Engine
@_exported import SurfaceWire

/// The Mac app (or the CLI) answers surface requests through this.
public protocol SurfaceBackend: AnyObject, Sendable {
    func snapshot() -> SurfaceSnapshot
    func press(deckID: String, position: Int, device: PairedDevice)
    func run(commandID: String, device: PairedDevice)
    func transport(_ action: String, device: PairedDevice)
    func search(_ query: String) -> [SearchResult]
    /// The icon a command has on the Mac, for its row in a phone's search.
    func icon(forCommand id: String) -> CommandIcon?
    func pressItem(surfaceID: String, itemID: String, device: PairedDevice)
    func moveFader(surfaceID: String, itemID: String, value: Double, device: PairedDevice)
    /// A relative fader moved by `delta` (-1 to 1) since the phone last said.
    func nudgeFader(surfaceID: String, itemID: String, delta: Double, device: PairedDevice)
    /// The finger lifted off a fader; `total` is how far a relative fader's whole drag moved.
    func releaseFader(surfaceID: String, itemID: String, total: Double?, device: PairedDevice)
    /// Text typed into a text field and sent with Go.
    func submitText(surfaceID: String, itemID: String, text: String, device: PairedDevice)
    /// A list's row was tapped: its place in the rows the phone was sent.
    func pickRow(surfaceID: String, itemID: String, row: Int, device: PairedDevice)
    /// An XY pad moved to (x, y), each 0 to 1.
    func moveXY(surfaceID: String, itemID: String, x: Double, y: Double, device: PairedDevice)
    /// A surface preset was chosen on a phone, such as Insert B.
    func choosePreset(surfaceID: String, name: String, device: PairedDevice)
}

/// A command's symbol, the Mac's picture of it, and the top and bottom color of its tile.
public struct CommandIcon: Sendable {
    public var name: String
    public var picture: String?
    public var tile: [String]
    public init(name: String, picture: String?, tile: [String]) { self.name = name; self.picture = picture; self.tile = tile }
}

extension SurfaceBackend {
    public func icon(forCommand id: String) -> CommandIcon? { nil }
    public func pressItem(surfaceID: String, itemID: String, device: PairedDevice) {}
    public func moveFader(surfaceID: String, itemID: String, value: Double, device: PairedDevice) {}
    public func nudgeFader(surfaceID: String, itemID: String, delta: Double, device: PairedDevice) {}
    public func releaseFader(surfaceID: String, itemID: String, total: Double?, device: PairedDevice) {}
    public func submitText(surfaceID: String, itemID: String, text: String, device: PairedDevice) {}
    public func moveXY(surfaceID: String, itemID: String, x: Double, y: Double, device: PairedDevice) {}
    public func pickRow(surfaceID: String, itemID: String, row: Int, device: PairedDevice) {}
    public func choosePreset(surfaceID: String, name: String, device: PairedDevice) {}
}

/// A connection's bytes, whichever transport carries them.
public protocol ByteStream: AnyObject {
    var peerAddress: String { get }
    /// Blocks until bytes arrive. Nil when the connection closed.
    func read() -> Data?
    func write(_ data: Data)
    func close()
}

// MARK: Server

/// Serves the surface web app, the pairing API and a WebSocket for live state.
/// A surface can run commands and read state. It can't edit commands or read files.
public final class SurfaceServer: @unchecked Sendable {
    public let pairing: PairingStore
    public let webRoot: URL
    public weak var backend: SurfaceBackend?
    /// Off by default for anything not on the local network.
    public var allowNonLocalPeers = false

    private let lock = NSLock()
    private var sockets: [ObjectIdentifier: (stream: ByteStream, device: PairedDevice)] = [:]
    private var lastSnapshot: Data?

    public init(pairing: PairingStore, webRoot: URL) {
        self.pairing = pairing
        self.webRoot = webRoot
    }

    public var connectedDevices: [PairedDevice] { lock.lock(); defer { lock.unlock() }; return sockets.values.map(\.device) }
    /// Called with the names of connected phones and tablets whenever one connects or goes away.
    public var onConnectedDevicesChanged: (@Sendable ([String]) -> Void)?
    /// Called when someone touches a control on a phone, before it's handled. Not for what the page asks by itself.
    public var onInput: (@Sendable () -> Void)?
    private static let touches: Set<String> = ["press", "pressItem", "fader", "faderRelease", "text", "row", "xy", "preset", "run", "transport"]

    private func devicesChanged() { onConnectedDevicesChanged?(connectedDevices.map(\.name)) }

    /// Runs one connection to completion. Call on its own thread.
    public func handle(_ stream: ByteStream) {
        defer { stream.close() }
        guard allowNonLocalPeers || LocalNetwork.isLocal(stream.peerAddress) else {
            stream.write(HTTPResponse.error(403, "Only devices on this network can connect.").serialized())
            return
        }
        var buffer = Data()
        while true {
            do {
                if let (req, used) = try HTTPRequest.parse(buffer) {
                    buffer.removeFirst(used)
                    if req.path == "/ws", let hs = WebSocket.handshake(req) {
                        stream.write(hs.serialized())
                        runWebSocket(stream, leftover: buffer)
                        return
                    }
                    stream.write(respond(req).serialized())
                    return
                }
            } catch {
                stream.write(HTTPResponse.error(400, "Bad request").serialized())
                return
            }
            guard let more = stream.read(), !more.isEmpty else { return }
            buffer.append(more)
        }
    }

    // MARK: HTTP routes

    public func respond(_ req: HTTPRequest) -> HTTPResponse {
        switch (req.method, req.path) {
        case ("POST", "/api/pair"):
            struct Body: Decodable { var code: String; var name: String? }
            guard let body = try? JSONDecoder().decode(Body.self, from: req.body) else { return .error(400, "Send a pairing code.") }
            do {
                let (device, token) = try pairing.pair(code: body.code, deviceName: body.name ?? "")
                return .json(["token": token, "deviceID": device.id, "deviceName": device.name])
            } catch let e as PairingStore.PairError {
                switch e {
                case .noPairingInProgress: return .error(409, "Choose Pair on the Mac first.")
                case .wrongCode: return .error(401, "That code doesn't match. Check the code on the Mac.")
                case .expired: return .error(401, "That code expired. Choose Pair on the Mac again.")
                case .tooManyAttempts: return .error(429, "Too many wrong codes. Choose Pair on the Mac again.")
                }
            } catch {
                return .error(500, "Pairing failed.")
            }
        case ("GET", "/api/state"):
            guard pairing.device(forToken: req.bearerToken) != nil, let backend else { return .error(401, "Pair this device first.") }
            return .json(backend.snapshot())
        case ("POST", "/api/run"):
            guard let device = pairing.device(forToken: req.bearerToken), let backend else { return .error(401, "Pair this device first.") }
            guard let id = (try? JSONValue.decode(req.body))?["commandID"]?.stringValue else { return .error(400, "Name a command.") }
            backend.run(commandID: id, device: device)
            return HTTPResponse(status: 204)
        case ("GET", _):
            return staticFile(req.path)
        default:
            return .error(405, "Not allowed.")
        }
    }

    func staticFile(_ path: String) -> HTTPResponse {
        var rel = path == "/" ? "index.html" : String(path.drop(while: { $0 == "/" }))
        if rel.contains("..") { return .error(404, "Not found") }
        if rel.isEmpty { rel = "index.html" }
        let url = webRoot.appendingPathComponent(rel)
        guard let data = try? Data(contentsOf: url) else {
            // Single page app: unknown paths get the shell.
            if !rel.contains("."), let shell = try? Data(contentsOf: webRoot.appendingPathComponent("index.html")) {
                return HTTPResponse(headers: ["Content-Type": HTTPResponse.mimeType("html")], body: shell)
            }
            return .error(404, "Not found")
        }
        return HTTPResponse(headers: ["Content-Type": HTTPResponse.mimeType(url.pathExtension), "Cache-Control": "no-cache"], body: data)
    }

    // MARK: WebSocket

    func runWebSocket(_ stream: ByteStream, leftover: Data) {
        var buffer = leftover
        var device: PairedDevice?
        let key = ObjectIdentifier(stream)
        defer {
            lock.lock(); let was = sockets.removeValue(forKey: key) != nil; lock.unlock()
            if was { devicesChanged() }
        }
        let deadline = Date().addingTimeInterval(10)
        while true {
            do {
                while let (frame, used) = try WebSocket.decode(buffer) {
                    buffer.removeFirst(used)
                    switch frame.opcode {
                    case .close:
                        stream.write(WebSocket.encode(.init(opcode: .close, payload: Data())))
                        return
                    case .ping:
                        stream.write(WebSocket.encode(.init(opcode: .pong, payload: frame.payload)))
                    case .text:
                        guard let msg = try? JSONValue.decode(frame.payload) else { continue }
                        if device == nil {
                            guard msg["type"]?.stringValue == "hello", let d = pairing.device(forToken: msg["token"]?.stringValue) else {
                                send(stream, ["type": "error", "code": "unpaired", "message": "Pair this device first."])
                                stream.write(WebSocket.encode(.init(opcode: .close, payload: Data())))
                                return
                            }
                            device = d
                            lock.lock(); sockets[key] = (stream, d); lock.unlock()
                            devicesChanged()
                            var welcome: [String: JSONValue] = ["type": "welcome", "device": .string(d.name)]
                            if let snap = backend?.snapshot(), let j = try? JSONBridge.toJSON(snap) { welcome["snapshot"] = j }
                            send(stream, .object(welcome))
                        } else if let d = device {
                            handleMessage(msg, from: d, stream: stream)
                        }
                    default: break
                    }
                }
            } catch {
                return
            }
            if device == nil && Date() > deadline { return }
            guard let more = stream.read(), !more.isEmpty else { return }
            buffer.append(more)
        }
    }

    func handleMessage(_ msg: JSONValue, from device: PairedDevice, stream: ByteStream) {
        // A revoked device is cut off on its next message.
        guard pairing.devices.contains(where: { $0.id == device.id }) else {
            send(stream, ["type": "error", "code": "unpaired", "message": "This device was removed on the Mac."])
            stream.close()
            return
        }
        guard let backend else { return }
        if let type = msg["type"]?.stringValue, Self.touches.contains(type) { onInput?() }
        switch msg["type"]?.stringValue {
        case "press":
            if let deck = msg["deckID"]?.stringValue, let pos = msg["position"]?.intValue { backend.press(deckID: deck, position: pos, device: device) }
        case "pressItem":
            if let sid = msg["surfaceID"]?.stringValue, let iid = msg["itemID"]?.stringValue { backend.pressItem(surfaceID: sid, itemID: iid, device: device) }
        case "fader":
            if let sid = msg["surfaceID"]?.stringValue, let iid = msg["itemID"]?.stringValue {
                if let d = msg["delta"]?.doubleValue { backend.nudgeFader(surfaceID: sid, itemID: iid, delta: d, device: device) }
                else if let v = msg["value"]?.doubleValue { backend.moveFader(surfaceID: sid, itemID: iid, value: v, device: device) }
            }
        case "faderRelease":
            if let sid = msg["surfaceID"]?.stringValue, let iid = msg["itemID"]?.stringValue {
                backend.releaseFader(surfaceID: sid, itemID: iid, total: msg["total"]?.doubleValue, device: device)
            }
        case "text":
            if let sid = msg["surfaceID"]?.stringValue, let iid = msg["itemID"]?.stringValue, let t = msg["text"]?.stringValue {
                backend.submitText(surfaceID: sid, itemID: iid, text: t, device: device)
            }
        case "row":
            if let sid = msg["surfaceID"]?.stringValue, let iid = msg["itemID"]?.stringValue, let row = msg["row"]?.intValue, row >= 0 {
                backend.pickRow(surfaceID: sid, itemID: iid, row: row, device: device)
            }
        case "xy":
            if let sid = msg["surfaceID"]?.stringValue, let iid = msg["itemID"]?.stringValue, let x = msg["x"]?.doubleValue, let y = msg["y"]?.doubleValue {
                backend.moveXY(surfaceID: sid, itemID: iid, x: x, y: y, device: device)
            }
        case "preset":
            if let sid = msg["surfaceID"]?.stringValue, let name = msg["name"]?.stringValue { backend.choosePreset(surfaceID: sid, name: name, device: device) }
        case "run":
            if let id = msg["commandID"]?.stringValue { backend.run(commandID: id, device: device) }
        case "transport":
            if let a = msg["action"]?.stringValue, ["play", "stop", "rtz", "record"].contains(a) { backend.transport(a, device: device) }
        case "search":
            let results = backend.search(msg["query"]?.stringValue ?? "").prefix(30).filter { $0.kind == .command || $0.kind == .preset }
            send(stream, ["type": "searchResults", "query": msg["query"] ?? "",
                          "results": .array(results.map { r in
                              var hit: [String: JSONValue] = ["id": .string(r.id), "title": .string(r.title), "subtitle": .string(r.subtitle)]
                              if let icon = backend.icon(forCommand: r.id) {
                                  hit["icon"] = .string(icon.name)
                                  hit["iconTile"] = .array(icon.tile.map { .string($0) })
                                  if let p = icon.picture { hit["picture"] = .string(p) }
                              }
                              return .object(hit)
                          })])
        case "snapshot":
            if let j = try? JSONBridge.toJSON(backend.snapshot()) { send(stream, ["type": "snapshot", "snapshot": j]) }
        case "mixer":
            // Faders need a native DAW connection (V2). Until then the surface shows an empty state.
            send(stream, ["type": "error", "message": "The mixer needs a DAW connection on the Mac."])
        case "ping":
            send(stream, ["type": "pong", "t": msg["t"] ?? .null])
        default:
            send(stream, ["type": "error", "message": "Unknown request."])
        }
    }

    func send(_ stream: ByteStream, _ value: JSONValue) {
        guard let s = try? JSONValue.encodeString(value, pretty: false) else { return }
        stream.write(WebSocket.text(s))
    }

    /// Pushes a fresh snapshot to every connected device. Skipped when nothing changed.
    public func broadcastSnapshot() {
        guard let snap = backend?.snapshot(), let j = try? JSONBridge.toJSON(snap),
              let data = try? JSONValue.encode(["type": "snapshot", "snapshot": j], pretty: false) else { return }
        lock.lock()
        if data == lastSnapshot { lock.unlock(); return }
        lastSnapshot = data
        let targets = sockets.values.map(\.stream)
        lock.unlock()
        let frame = WebSocket.encode(.init(opcode: .text, payload: data))
        targets.forEach { $0.write(frame) }
    }

    /// Short-lived events, such as a run starting or failing, so the surface can flash the button.
    public func broadcast(event: JSONValue) {
        guard let s = try? JSONValue.encodeString(event, pretty: false) else { return }
        lock.lock(); let targets = sockets.values.map(\.stream); lock.unlock()
        let frame = WebSocket.text(s)
        targets.forEach { $0.write(frame) }
    }

    /// Sends an event to some paired devices only, such as a Show deck step naming one phone.
    public func send(event: JSONValue, toDeviceIDs ids: Set<String>) {
        guard let s = try? JSONValue.encodeString(event, pretty: false) else { return }
        lock.lock(); let targets = sockets.values.filter { ids.contains($0.device.id) }.map(\.stream); lock.unlock()
        let frame = WebSocket.text(s)
        targets.forEach { $0.write(frame) }
    }

    /// Drops the sockets of a revoked device right away.
    public func disconnect(deviceID: String) {
        lock.lock()
        let victims = sockets.filter { $0.value.device.id == deviceID }
        for k in victims.keys { sockets[k] = nil }
        lock.unlock()
        victims.values.forEach { $0.stream.close() }
        if !victims.isEmpty { devicesChanged() }
    }
}

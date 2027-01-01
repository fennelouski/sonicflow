import Foundation
import SurfaceWire

/// What the app sends the Mac. The Mac's side is SurfaceServer.handleMessage.
public enum RemoteRequest: Equatable, Sendable {
    case hello(token: String)
    case press(deckID: String, position: Int)
    case pressItem(surfaceID: String, itemID: String)
    case fader(surfaceID: String, itemID: String, value: Double)
    case nudge(surfaceID: String, itemID: String, delta: Double)
    case faderRelease(surfaceID: String, itemID: String, total: Double?)
    case xy(surfaceID: String, itemID: String, x: Double, y: Double)
    case text(surfaceID: String, itemID: String, text: String)
    case row(surfaceID: String, itemID: String, row: Int)
    case preset(surfaceID: String, name: String)
    case run(commandID: String)
    case transport(Transport)
    case search(String)
    case ping(Int)

    public enum Transport: String, Sendable, CaseIterable { case rtz, play, stop, record }

    public func encoded() throws -> String {
        func round3(_ v: Double) -> Double { (v * 1000).rounded() / 1000 }
        let body: [String: Any]
        switch self {
        case .hello(let token): body = ["type": "hello", "token": token]
        case .press(let d, let p): body = ["type": "press", "deckID": d, "position": p]
        case .pressItem(let s, let i): body = ["type": "pressItem", "surfaceID": s, "itemID": i]
        case .fader(let s, let i, let v): body = ["type": "fader", "surfaceID": s, "itemID": i, "value": round3(v)]
        case .nudge(let s, let i, let d): body = ["type": "fader", "surfaceID": s, "itemID": i, "delta": round3(d)]
        case .faderRelease(let s, let i, let t):
            var b: [String: Any] = ["type": "faderRelease", "surfaceID": s, "itemID": i]
            if let t { b["total"] = round3(t) }
            body = b
        case .xy(let s, let i, let x, let y): body = ["type": "xy", "surfaceID": s, "itemID": i, "x": round3(x), "y": round3(y)]
        case .text(let s, let i, let t): body = ["type": "text", "surfaceID": s, "itemID": i, "text": t]
        case .row(let s, let i, let r): body = ["type": "row", "surfaceID": s, "itemID": i, "row": r]
        case .preset(let s, let n): body = ["type": "preset", "surfaceID": s, "name": n]
        case .run(let id): body = ["type": "run", "commandID": id]
        case .transport(let t): body = ["type": "transport", "action": t.rawValue]
        case .search(let q): body = ["type": "search", "query": q]
        case .ping(let t): body = ["type": "ping", "t": t]
        }
        return String(decoding: try JSONSerialization.data(withJSONObject: body, options: [.sortedKeys]), as: UTF8.self)
    }
}

public struct SearchHit: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var title: String
    public var subtitle: String
    /// The command's symbol, such as "sf:scissors", its tile's top and bottom color, and the Mac's picture of it.
    public var icon: String?
    public var iconTile: [String]?
    public var picture: String?
}

/// What the Mac sends the app.
public enum RemoteEvent: Equatable, Sendable {
    case welcome(SurfaceSnapshot?)
    case snapshot(SurfaceSnapshot)
    case runStarted(name: String)
    case runFinished(RunResult)
    /// Show a deck, or "surface:" and a surface's ID. `follow` means the Mac's front app changed, not that a step asked.
    case showDeck(id: String, follow: Bool)
    case searchResults(query: String, hits: [SearchHit])
    case unpaired(String)
    case problem(String)
    case pong
    /// From a newer SonicFlow; nothing to do.
    case unknown

    public struct RunResult: Equatable, Sendable {
        public var name: String
        public var failed: Bool
        public var message: String?
        /// The key it was started from, as KeyID spells it.
        public var key: String?
    }

    private struct Raw: Decodable {
        var type: String
        var snapshot: SurfaceSnapshot?
        var name: String?, status: String?, message: String?, code: String?
        var deckID: String?, position: Int?, surfaceID: String?, itemID: String?, row: Int?, commandID: String?, transport: String?, follow: Bool?
        var query: String?, results: [SearchHit]?
    }

    public init(_ data: Data) throws {
        let r = try JSONDecoder().decode(Raw.self, from: data)
        switch r.type {
        case "welcome": self = .welcome(r.snapshot)
        case "snapshot": self = r.snapshot.map { .snapshot($0) } ?? .unknown
        case "runStarted": self = .runStarted(name: r.name ?? "")
        case "runFinished":
            var key: String?
            if let d = r.deckID, let p = r.position { key = KeyID.deck(d, p) }
            if let s = r.surfaceID, let i = r.itemID { key = r.row.map { KeyID.row(s, i, $0) } ?? KeyID.surface(s, i) }
            if let t = r.transport { key = KeyID.transport(t) }
            if let c = r.commandID { key = KeyID.command(c) }
            self = .runFinished(.init(name: r.name ?? "Command", failed: r.status == "failed", message: r.message, key: key))
        case "showDeck": self = r.deckID.map { .showDeck(id: $0, follow: r.follow ?? false) } ?? .unknown
        case "searchResults": self = .searchResults(query: r.query ?? "", hits: r.results ?? [])
        case "error": self = r.code == "unpaired" ? .unpaired(r.message ?? "Pair this device again.") : .problem(r.message ?? "Something went wrong on the Mac.")
        case "pong": self = .pong
        default: self = .unknown
        }
    }
}

/// Names a key on a deck or a designed surface, to light the one that was pressed.
public enum KeyID {
    public static let surfacePrefix = "surface:"
    public static func deck(_ id: String, _ position: Int) -> String { "\(id):\(position)" }
    public static func surface(_ id: String, _ itemID: String) -> String { "\(surfacePrefix)\(id):\(itemID)" }
    /// A list's row, a transport key and a command run from search.
    public static func row(_ id: String, _ itemID: String, _ row: Int) -> String { "\(surface(id, itemID)):\(row)" }
    public static func transport(_ action: String) -> String { "transport:\(action)" }
    public static func command(_ id: String) -> String { "command:\(id)" }
}

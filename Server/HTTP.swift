import Foundation
import Engine

public struct HTTPRequest: Sendable {
    public var method: String
    public var path: String
    public var query: [String: String]
    public var headers: [String: String]
    public var body: Data

    public func header(_ name: String) -> String? { headers[name.lowercased()] }

    public var bearerToken: String? {
        guard let auth = header("authorization"), auth.lowercased().hasPrefix("bearer ") else { return nil }
        return String(auth.dropFirst(7)).trimmingCharacters(in: .whitespaces)
    }

    public var isWebSocketUpgrade: Bool {
        header("upgrade")?.lowercased() == "websocket" && (header("connection")?.lowercased().contains("upgrade") ?? false)
    }

    /// Parses a request head plus body. Returns nil if more bytes are needed.
    public static func parse(_ data: Data) throws -> (HTTPRequest, consumed: Int)? {
        guard let headEnd = data.firstRange(of: Data("\r\n\r\n".utf8)) else {
            if data.count > 16 * 1024 { throw ServerError.badRequest("Request head too large") }
            return nil
        }
        let head = String(decoding: data[data.startIndex..<headEnd.lowerBound], as: UTF8.self)
        var lines = head.components(separatedBy: "\r\n")
        let requestLine = lines.removeFirst().split(separator: " ")
        guard requestLine.count >= 2 else { throw ServerError.badRequest("Bad request line") }
        var headers: [String: String] = [:]
        for l in lines {
            guard let colon = l.firstIndex(of: ":") else { continue }
            headers[l[..<colon].trimmingCharacters(in: .whitespaces).lowercased()] = l[l.index(after: colon)...].trimmingCharacters(in: .whitespaces)
        }
        let length = Int(headers["content-length"] ?? "0") ?? 0
        if length > 1_000_000 { throw ServerError.badRequest("Body too large") }
        let bodyStart = headEnd.upperBound
        guard data.count - (bodyStart - data.startIndex) >= length else { return nil }
        let target = String(requestLine[1])
        let parts = target.split(separator: "?", maxSplits: 1)
        var query: [String: String] = [:]
        if parts.count == 2 {
            for pair in parts[1].split(separator: "&") {
                let kv = pair.split(separator: "=", maxSplits: 1)
                let k = String(kv[0]).removingPercentEncoding ?? String(kv[0])
                query[k] = kv.count > 1 ? (String(kv[1]).replacingOccurrences(of: "+", with: " ").removingPercentEncoding ?? "") : ""
            }
        }
        let req = HTTPRequest(method: String(requestLine[0]).uppercased(), path: String(parts[0]).removingPercentEncoding ?? String(parts[0]),
                              query: query, headers: headers, body: Data(data[bodyStart..<(bodyStart + length)]))
        return (req, bodyStart - data.startIndex + length)
    }
}

public struct HTTPResponse: Sendable {
    public var status: Int
    public var headers: [String: String]
    public var body: Data

    public init(status: Int = 200, headers: [String: String] = [:], body: Data = Data()) {
        self.status = status; self.headers = headers; self.body = body
    }

    public static func json<T: Encodable>(_ value: T, status: Int = 200) -> HTTPResponse {
        let data = (try? JSONEncoder.iso.encode(value)) ?? Data("{}".utf8)
        return HTTPResponse(status: status, headers: ["Content-Type": "application/json; charset=utf-8"], body: data)
    }
    public static func error(_ status: Int, _ message: String) -> HTTPResponse { json(["error": message], status: status) }

    public func serialized() -> Data {
        var h = headers
        h["Content-Length"] = String(body.count)
        h["Connection"] = h["Connection"] ?? "close"
        h["X-Content-Type-Options"] = "nosniff"
        h["Cache-Control"] = h["Cache-Control"] ?? "no-store"
        var head = "HTTP/1.1 \(status) \(Self.reason(status))\r\n"
        for (k, v) in h.sorted(by: { $0.key < $1.key }) { head += "\(k): \(v)\r\n" }
        head += "\r\n"
        return Data(head.utf8) + body
    }

    static func reason(_ s: Int) -> String {
        [101: "Switching Protocols", 200: "OK", 204: "No Content", 400: "Bad Request", 401: "Unauthorized", 403: "Forbidden",
         404: "Not Found", 405: "Method Not Allowed", 409: "Conflict", 429: "Too Many Requests", 500: "Internal Server Error"][s] ?? "OK"
    }

    public static func mimeType(_ ext: String) -> String {
        ["html": "text/html; charset=utf-8", "js": "text/javascript; charset=utf-8", "css": "text/css; charset=utf-8",
         "json": "application/json", "webmanifest": "application/manifest+json", "svg": "image/svg+xml", "png": "image/png",
         "jpg": "image/jpeg", "jpeg": "image/jpeg", "gif": "image/gif", "webp": "image/webp", "ico": "image/x-icon", "woff2": "font/woff2", "map": "application/json"][ext.lowercased()] ?? "application/octet-stream"
    }
}

public enum ServerError: Error, Equatable {
    case badRequest(String)
    case closed
}

/// Only devices on the local network may connect: loopback, RFC 1918, link-local and unique-local IPv6.
public enum LocalNetwork {
    public static func isLocal(_ address: String) -> Bool {
        var a = address.lowercased()
        if a.hasPrefix("::ffff:") { a = String(a.dropFirst(7)) }
        if a == "::1" || a.hasPrefix("fe80:") || a.hasPrefix("fc") || a.hasPrefix("fd") { return true }
        let p = a.split(separator: ".").compactMap { Int($0) }
        guard p.count == 4 else { return false }
        switch (p[0], p[1]) {
        case (127, _), (10, _), (192, 168), (169, 254): return true
        case (172, 16...31): return true
        default: return false
        }
    }
}

import Foundation

// A small gRPC client codec: HTTP/2 frames without TLS (h2c, as local gRPC servers such as
// Pro Tools' scripting SDK speak it), HPACK header coding and gRPC's length-prefixed messages.
// It covers one unary call per connection, which is all SonicFlow needs, and has no dependencies.
// The socket that carries the bytes lives with the action that uses it.

public enum GRPCError: Error, LocalizedError, Equatable, Sendable {
    case protocolError(String)
    case status(code: Int, message: String)
    case closed

    public var errorDescription: String? {
        switch self {
        case .protocolError(let m): return "The connection broke the HTTP/2 rules: \(m)"
        case .status(let code, let message): return message.isEmpty ? "The call failed with gRPC status \(code)." : "The call failed with gRPC status \(code): \(message)"
        case .closed: return "The connection closed before the answer arrived."
        }
    }
}

public struct HTTP2Frame: Equatable, Sendable {
    public enum Kind: UInt8, Sendable { case data = 0, headers = 1, priority = 2, rstStream = 3, settings = 4, pushPromise = 5, ping = 6, goAway = 7, windowUpdate = 8, continuation = 9 }
    public static let endStream: UInt8 = 0x1, ack: UInt8 = 0x1, endHeaders: UInt8 = 0x4, padded: UInt8 = 0x8, priorityFlag: UInt8 = 0x20

    public var type: UInt8
    public var flags: UInt8
    public var stream: UInt32
    public var payload: [UInt8]

    public init(_ kind: Kind, flags: UInt8 = 0, stream: UInt32 = 0, payload: [UInt8] = []) {
        self.type = kind.rawValue; self.flags = flags; self.stream = stream; self.payload = payload
    }

    public var kind: Kind? { Kind(rawValue: type) }
    public func has(_ flag: UInt8) -> Bool { flags & flag != 0 }

    public func encoded() -> [UInt8] {
        let n = payload.count
        var out: [UInt8] = [UInt8(n >> 16 & 0xff), UInt8(n >> 8 & 0xff), UInt8(n & 0xff), type, flags]
        out += HTTP2Frame.be32(stream & 0x7fff_ffff)
        return out + payload
    }

    /// The first whole frame in `bytes` and how many bytes it took, or nil if more are needed.
    public static func parse(_ bytes: ArraySlice<UInt8>) -> (HTTP2Frame, Int)? {
        guard bytes.count >= 9 else { return nil }
        let b = bytes.startIndex
        let n = Int(bytes[b]) << 16 | Int(bytes[b + 1]) << 8 | Int(bytes[b + 2])
        guard bytes.count >= 9 + n else { return nil }
        var f = HTTP2Frame(.data)
        f.type = bytes[b + 3]; f.flags = bytes[b + 4]
        f.stream = be32(bytes[(b + 5)..<(b + 9)]) & 0x7fff_ffff
        f.payload = Array(bytes[(b + 9)..<(b + 9 + n)])
        return (f, 9 + n)
    }

    static func be32(_ v: UInt32) -> [UInt8] { [UInt8(v >> 24 & 0xff), UInt8(v >> 16 & 0xff), UInt8(v >> 8 & 0xff), UInt8(v & 0xff)] }
    static func be32<C: Collection>(_ b: C) -> UInt32 where C.Element == UInt8 { b.reduce(0) { $0 << 8 | UInt32($1) } }
}

public enum HPACK {
    /// Header fields as literals that never enter the table, with plain (not Huffman) strings: always valid, and simple.
    public static func encode(_ headers: [(String, String)]) -> [UInt8] {
        var out: [UInt8] = []
        for (name, value) in headers {
            out.append(0x00)
            out += string(Array(name.lowercased().utf8))
            out += string(Array(value.utf8))
        }
        return out
    }

    static func string(_ s: [UInt8]) -> [UInt8] { integer(s.count, prefixBits: 7, firstByte: 0) + s }

    static func integer(_ value: Int, prefixBits: Int, firstByte: UInt8) -> [UInt8] {
        let max = (1 << prefixBits) - 1
        if value < max { return [firstByte | UInt8(value)] }
        var out = [firstByte | UInt8(max)], rest = value - max
        while rest >= 128 { out.append(UInt8(rest % 128 + 128)); rest /= 128 }
        out.append(UInt8(rest))
        return out
    }

    /// Decodes header blocks, keeping the dynamic table between blocks of one connection.
    public struct Decoder: Sendable {
        var table: [(String, String)] = []
        var size = 0
        var maxSize = 4096

        public init() {}

        public mutating func decode(_ block: [UInt8]) throws -> [(String, String)] {
            var i = 0, out: [(String, String)] = []
            while i < block.count {
                let b = block[i]
                if b & 0x80 != 0 {
                    let index = try HPACK.readInteger(block, &i, prefixBits: 7)
                    out.append(try field(index))
                } else if b & 0x40 != 0 {
                    let f = try literal(block, &i, prefixBits: 6)
                    out.append(f); insert(f)
                } else if b & 0x20 != 0 {
                    maxSize = try HPACK.readInteger(block, &i, prefixBits: 5)
                    evict()
                } else {
                    out.append(try literal(block, &i, prefixBits: 4))
                }
            }
            return out
        }

        func field(_ index: Int) throws -> (String, String) {
            let s = HPACKTables.staticTable
            if index >= 1 && index <= s.count { return s[index - 1] }
            let d = index - s.count - 1
            guard index > 0, d < table.count else { throw GRPCError.protocolError("header index \(index) is out of range") }
            return table[d]
        }

        mutating func literal(_ block: [UInt8], _ i: inout Int, prefixBits: Int) throws -> (String, String) {
            let index = try HPACK.readInteger(block, &i, prefixBits: prefixBits)
            let name = index == 0 ? try HPACK.readString(block, &i) : try field(index).0
            return (name, try HPACK.readString(block, &i))
        }

        mutating func insert(_ f: (String, String)) {
            table.insert(f, at: 0)
            size += f.0.utf8.count + f.1.utf8.count + 32
            evict()
        }

        mutating func evict() {
            while size > maxSize, let last = table.popLast() { size -= last.0.utf8.count + last.1.utf8.count + 32 }
        }
    }

    static func readInteger(_ b: [UInt8], _ i: inout Int, prefixBits: Int) throws -> Int {
        guard i < b.count else { throw GRPCError.protocolError("a header block ended early") }
        let max = (1 << prefixBits) - 1
        var value = Int(b[i]) & max
        i += 1
        if value < max { return value }
        var shift = 0
        while true {
            guard i < b.count, shift < 28 else { throw GRPCError.protocolError("a header number is too long") }
            let byte = b[i]; i += 1
            value += Int(byte & 0x7f) << shift
            shift += 7
            if byte & 0x80 == 0 { return value }
        }
    }

    static func readString(_ b: [UInt8], _ i: inout Int) throws -> String {
        guard i < b.count else { throw GRPCError.protocolError("a header block ended early") }
        let huffman = b[i] & 0x80 != 0
        let n = try readInteger(b, &i, prefixBits: 7)
        guard i + n <= b.count else { throw GRPCError.protocolError("a header string runs past its block") }
        let raw = Array(b[i..<(i + n)]); i += n
        let bytes = huffman ? try huffmanDecode(raw) : raw
        return String(decoding: bytes, as: UTF8.self)
    }

    /// Codes keyed by bit length then code, built once from RFC 7541's table.
    static let huffmanLookup: [Int: [UInt32: UInt16]] = {
        var map: [Int: [UInt32: UInt16]] = [:]
        for (sym, code) in HPACKTables.codes.enumerated() { map[Int(HPACKTables.lengths[sym]), default: [:]][code] = UInt16(sym) }
        return map
    }()

    public static func huffmanEncode(_ s: [UInt8]) -> [UInt8] {
        var out: [UInt8] = [], acc: UInt64 = 0, bits = 0
        for byte in s {
            acc = acc << UInt64(HPACKTables.lengths[Int(byte)]) | UInt64(HPACKTables.codes[Int(byte)])
            bits += Int(HPACKTables.lengths[Int(byte)])
            while bits >= 8 { bits -= 8; out.append(UInt8(acc >> UInt64(bits) & 0xff)) }
        }
        if bits > 0 { out.append(UInt8((acc << UInt64(8 - bits) | (1 << UInt64(8 - bits) - 1)) & 0xff)) }
        return out
    }

    public static func huffmanDecode(_ b: [UInt8]) throws -> [UInt8] {
        var out: [UInt8] = [], code: UInt32 = 0, len = 0
        for byte in b {
            for bit in (0..<8).reversed() {
                code = code << 1 | UInt32(byte >> UInt8(bit) & 1)
                len += 1
                if len >= 5, let sym = huffmanLookup[len]?[code] {
                    guard sym < 256 else { throw GRPCError.protocolError("a header string holds the end-of-string code") }
                    out.append(UInt8(sym)); code = 0; len = 0
                } else if len > 30 {
                    throw GRPCError.protocolError("a header string isn't valid Huffman code")
                }
            }
        }
        // What's left must be padding: fewer than 8 bits, all ones.
        guard len < 8, code == (1 << UInt32(len)) - 1 else { throw GRPCError.protocolError("a header string has bad padding") }
        return out
    }
}

/// One unary gRPC call over HTTP/2 without TLS. Feed it what the server sends; it says what to send back and when the answer is complete.
public struct GRPCUnaryCall: Sendable {
    public static let preface = Array("PRI * HTTP/2.0\r\n\r\nSM\r\n\r\n".utf8)
    static let stream: UInt32 = 1
    static let bigWindow: UInt32 = 0x7fff_ffff
    /// What a peer may take before it sends a window update; requests over this are refused rather than stalled.
    public static let maxRequest = 65_535 - 5

    public let authority: String
    public let path: String
    public let message: [UInt8]
    public let timeoutMs: Int?

    var buffer: [UInt8] = []
    var decoder = HPACK.Decoder()
    var headerBlock: [UInt8] = []
    var blockEndsStream = false
    var data: [UInt8] = []
    public private(set) var headers: [(String, String)] = []
    public private(set) var trailers: [(String, String)] = []
    public private(set) var finished = false
    var maxFrame = 16_384

    public init(authority: String, path: String, message: [UInt8], timeoutMs: Int? = nil) {
        self.authority = authority; self.path = path; self.message = message; self.timeoutMs = timeoutMs
    }

    /// Everything the client sends first: preface, settings, a window big enough for any answer, and the request.
    public func opening() throws -> [UInt8] {
        guard message.count <= GRPCUnaryCall.maxRequest else { throw GRPCError.protocolError("the request is \(message.count) bytes, more than one call can carry") }
        var out = GRPCUnaryCall.preface
        // ENABLE_PUSH 0, INITIAL_WINDOW_SIZE as large as allowed.
        out += HTTP2Frame(.settings, payload: [0, 2] + HTTP2Frame.be32(0) + [0, 4] + HTTP2Frame.be32(GRPCUnaryCall.bigWindow)).encoded()
        out += HTTP2Frame(.windowUpdate, payload: HTTP2Frame.be32(GRPCUnaryCall.bigWindow - 65_535)).encoded()
        var h: [(String, String)] = [(":method", "POST"), (":scheme", "http"), (":path", path), (":authority", authority),
                                     ("content-type", "application/grpc"), ("te", "trailers"), ("user-agent", "sonicflow-grpc")]
        if let t = timeoutMs { h.append(("grpc-timeout", "\(t)m")) }
        out += HTTP2Frame(.headers, flags: HTTP2Frame.endHeaders, stream: GRPCUnaryCall.stream, payload: HPACK.encode(h)).encoded()
        let body = GRPCUnaryCall.framed(message)
        var i = 0
        while i < body.count {
            let end = min(body.count, i + maxFrame)
            out += HTTP2Frame(.data, flags: end == body.count ? HTTP2Frame.endStream : 0, stream: GRPCUnaryCall.stream, payload: Array(body[i..<end])).encoded()
            i = end
        }
        return out
    }

    /// gRPC's message prefix: not compressed, then the length.
    public static func framed(_ message: [UInt8]) -> [UInt8] { [0] + HTTP2Frame.be32(UInt32(message.count)) + message }

    /// Takes bytes from the server and gives any bytes to send back, such as settings and ping acknowledgements.
    public mutating func receive(_ bytes: [UInt8]) throws -> [UInt8] {
        buffer += bytes
        var reply: [UInt8] = [], used = 0
        while !finished, let (frame, n) = HTTP2Frame.parse(buffer[used...]) {
            used += n
            reply += try handle(frame)
        }
        buffer.removeFirst(used)
        return reply
    }

    mutating func handle(_ f: HTTP2Frame) throws -> [UInt8] {
        switch f.kind {
        case .settings:
            if f.has(HTTP2Frame.ack) { return [] }
            var i = 0
            while i + 6 <= f.payload.count {
                let id = Int(f.payload[i]) << 8 | Int(f.payload[i + 1])
                let value = HTTP2Frame.be32(f.payload[(i + 2)..<(i + 6)])
                if id == 5 { maxFrame = Int(value) }
                i += 6
            }
            return HTTP2Frame(.settings, flags: HTTP2Frame.ack).encoded()
        case .ping:
            return f.has(HTTP2Frame.ack) ? [] : HTTP2Frame(.ping, flags: HTTP2Frame.ack, payload: f.payload).encoded()
        case .goAway:
            let code = f.payload.count >= 8 ? HTTP2Frame.be32(f.payload[4..<8]) : 0
            let last = f.payload.count >= 4 ? HTTP2Frame.be32(f.payload[0..<4]) : 0
            if last < GRPCUnaryCall.stream || code != 0 {
                let why = f.payload.count > 8 ? String(decoding: f.payload[8...], as: UTF8.self) : ""
                throw GRPCError.protocolError("the server closed the connection (code \(code))\(why.isEmpty ? "" : ": \(why)")")
            }
            return []
        case .rstStream:
            guard f.stream == GRPCUnaryCall.stream else { return [] }
            throw GRPCError.protocolError("the server reset the call (code \(f.payload.count >= 4 ? HTTP2Frame.be32(f.payload[0..<4]) : 0))")
        case .headers:
            guard f.stream == GRPCUnaryCall.stream else { return [] }
            var p = try unpad(f)
            if f.has(HTTP2Frame.priorityFlag) { guard p.count >= 5 else { throw GRPCError.protocolError("a short HEADERS frame") }; p.removeFirst(5) }
            headerBlock = p
            blockEndsStream = f.has(HTTP2Frame.endStream)
            if f.has(HTTP2Frame.endHeaders) { try finishBlock() }
            return []
        case .continuation:
            guard f.stream == GRPCUnaryCall.stream else { return [] }
            headerBlock += f.payload
            if f.has(HTTP2Frame.endHeaders) { try finishBlock() }
            return []
        case .data:
            guard f.stream == GRPCUnaryCall.stream else { return [] }
            data += try unpad(f)
            if f.has(HTTP2Frame.endStream) { finished = true }
            return []
        default:
            return []
        }
    }

    func unpad(_ f: HTTP2Frame) throws -> [UInt8] {
        guard f.has(HTTP2Frame.padded) else { return f.payload }
        guard let pad = f.payload.first, Int(pad) < f.payload.count else { throw GRPCError.protocolError("bad padding") }
        return Array(f.payload[1..<(f.payload.count - Int(pad))])
    }

    mutating func finishBlock() throws {
        let fields = try decoder.decode(headerBlock)
        headerBlock = []
        // A trailers-only answer puts the status in the first and only block.
        if headers.isEmpty { headers = fields } else { trailers = fields }
        if blockEndsStream { finished = true }
    }

    /// The answer's message, once finished. Throws the gRPC status when it isn't OK.
    public func response() throws -> [UInt8] {
        guard finished else { throw GRPCError.closed }
        let fields = trailers.isEmpty ? headers : trailers
        let status = fields.first { $0.0 == "grpc-status" }.flatMap { Int($0.1) }
        if let s = status, s != 0 {
            let message = fields.first { $0.0 == "grpc-message" }?.1.removingPercentEncoding ?? ""
            throw GRPCError.status(code: s, message: message)
        }
        if let st = headers.first(where: { $0.0 == ":status" })?.1, st != "200" { throw GRPCError.protocolError("the server answered HTTP \(st)") }
        guard data.count >= 5 else {
            if status == nil { throw GRPCError.protocolError("the answer had no status") }
            return []
        }
        guard data[0] == 0 else { throw GRPCError.protocolError("the answer is compressed, which SonicFlow doesn't ask for") }
        let n = Int(HTTP2Frame.be32(data[1..<5]))
        guard data.count >= 5 + n else { throw GRPCError.protocolError("the answer was cut short") }
        return Array(data[5..<(5 + n)])
    }
}

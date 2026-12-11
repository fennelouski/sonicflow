import Foundation
import Engine

/// RFC 6455 framing, enough for text messages, ping/pong and close.
public enum WebSocket {
    static let guid = "258EAFA5-E914-47DA-95CA-C5AB0DC85B11"

    public static func acceptKey(for key: String) -> String {
        Data(SHA1.digest(Data((key + guid).utf8))).base64EncodedString()
    }

    public static func handshake(_ req: HTTPRequest) -> HTTPResponse? {
        guard req.isWebSocketUpgrade, let key = req.header("sec-websocket-key") else { return nil }
        return HTTPResponse(status: 101, headers: ["Upgrade": "websocket", "Connection": "Upgrade", "Sec-WebSocket-Accept": acceptKey(for: key)])
    }

    public enum Opcode: UInt8, Sendable { case continuation = 0, text = 1, binary = 2, close = 8, ping = 9, pong = 10 }

    public struct Frame: Equatable, Sendable {
        public var fin: Bool
        public var opcode: Opcode
        public var payload: Data
        public init(fin: Bool = true, opcode: Opcode, payload: Data) { self.fin = fin; self.opcode = opcode; self.payload = payload }
    }

    /// Server frames are never masked.
    public static func encode(_ f: Frame, mask: [UInt8]? = nil) -> Data {
        var d = Data([(f.fin ? 0x80 : 0) | f.opcode.rawValue])
        let n = f.payload.count
        let maskBit: UInt8 = mask == nil ? 0 : 0x80
        if n < 126 { d.append(maskBit | UInt8(n)) }
        else if n <= 0xFFFF { d.append(maskBit | 126); d.append(UInt8(n >> 8)); d.append(UInt8(n & 0xFF)) }
        else { d.append(maskBit | 127); for i in (0..<8).reversed() { d.append(UInt8((UInt64(n) >> (UInt64(i) * 8)) & 0xFF)) } }
        if let mask {
            d.append(contentsOf: mask)
            d.append(Data(f.payload.enumerated().map { $0.element ^ mask[$0.offset % 4] }))
        } else {
            d.append(f.payload)
        }
        return d
    }

    public static func text(_ s: String) -> Data { encode(Frame(opcode: .text, payload: Data(s.utf8))) }

    /// Decodes one frame from the front of `buffer`. Returns nil when more bytes are needed.
    public static func decode(_ buffer: Data) throws -> (Frame, consumed: Int)? {
        let b = [UInt8](buffer)
        guard b.count >= 2 else { return nil }
        guard let op = Opcode(rawValue: b[0] & 0x0F) else { throw ServerError.badRequest("Unknown opcode") }
        let masked = b[1] & 0x80 != 0
        var len = UInt64(b[1] & 0x7F)
        var i = 2
        if len == 126 {
            guard b.count >= 4 else { return nil }
            len = UInt64(b[2]) << 8 | UInt64(b[3]); i = 4
        } else if len == 127 {
            guard b.count >= 10 else { return nil }
            len = (0..<8).reduce(0) { $0 << 8 | UInt64(b[2 + $1]) }; i = 10
        }
        if len > 1_000_000 { throw ServerError.badRequest("Frame too large") }
        var mask: [UInt8] = []
        if masked {
            guard b.count >= i + 4 else { return nil }
            mask = Array(b[i..<(i + 4)]); i += 4
        }
        guard b.count >= i + Int(len) else { return nil }
        var payload = Array(b[i..<(i + Int(len))])
        if masked { for j in payload.indices { payload[j] ^= mask[j % 4] } }
        return (Frame(fin: b[0] & 0x80 != 0, opcode: op, payload: Data(payload)), i + Int(len))
    }
}

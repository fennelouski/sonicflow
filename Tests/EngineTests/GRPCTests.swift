import XCTest
@testable import Engine

final class GRPCTests: XCTestCase {
    func hex(_ s: String) -> [UInt8] {
        let c = Array(s.replacingOccurrences(of: " ", with: ""))
        return stride(from: 0, to: c.count, by: 2).map { UInt8(String(c[$0...$0 + 1]), radix: 16)! }
    }

    // RFC 7541 C.4: Huffman-coded strings.
    func testHuffmanMatchesTheRFC() throws {
        XCTAssertEqual(HPACK.huffmanEncode(Array("www.example.com".utf8)), hex("f1e3 c2e5 f23a 6ba0 ab90 f4ff"))
        XCTAssertEqual(String(decoding: try HPACK.huffmanDecode(hex("a8eb 1064 9cbf")), as: UTF8.self), "no-cache")
        XCTAssertEqual(String(decoding: try HPACK.huffmanDecode(hex("25a8 49e9 5bb8 e8b4 bf")), as: UTF8.self), "custom-value")
        for s in ["", "a", "grpc-status", "Pro Tools 2025.10 \u{e9}\u{1f}\u{ff}", String(repeating: "z", count: 300)] {
            XCTAssertEqual(try HPACK.huffmanDecode(HPACK.huffmanEncode(Array(s.utf8))), Array(s.utf8))
        }
        XCTAssertThrowsError(try HPACK.huffmanDecode([0x00])) // padding that isn't all ones
    }

    // RFC 7541 C.3 and C.4: two requests on one connection, the second using the dynamic table.
    func testDecoderKeepsItsTableAcrossBlocks() throws {
        var d = HPACK.Decoder()
        let first = try d.decode(hex("8286 8441 0f77 7777 2e65 7861 6d70 6c65 2e63 6f6d"))
        XCTAssertEqual(first.map { "\($0.0): \($0.1)" }, [":method: GET", ":scheme: http", ":path: /", ":authority: www.example.com"])
        let second = try d.decode(hex("8286 84be 5886 a8eb 1064 9cbf"))
        XCTAssertEqual(second.last?.0, "cache-control")
        XCTAssertEqual(second.last?.1, "no-cache")
        XCTAssertEqual(second[3].1, "www.example.com")
        XCTAssertThrowsError(try d.decode([0xff, 0x7f])) // an index past both tables
    }

    func testEncodedHeadersDecode() throws {
        var d = HPACK.Decoder()
        let h = [(":path", "/ptsl.PTSL/SendGrpcRequest"), ("te", "trailers"), ("x-long", String(repeating: "v", count: 200))]
        XCTAssertEqual(try d.decode(HPACK.encode(h)).map { $0.0 + "=" + $0.1 }, h.map { $0.0 + "=" + $0.1 })
    }

    func testFramesRoundTrip() {
        let f = HTTP2Frame(.data, flags: HTTP2Frame.endStream, stream: 1, payload: [1, 2, 3])
        let bytes = f.encoded()
        XCTAssertEqual(bytes.count, 12)
        XCTAssertNil(HTTP2Frame.parse(bytes.dropLast()[...]))
        let (back, n) = HTTP2Frame.parse(bytes[...])!
        XCTAssertEqual(back, f); XCTAssertEqual(n, 12)
    }

    /// The server's side of a call, framed as a server would send it.
    func serverFrames(status: Int, message: String = "", body: [UInt8]?) -> [UInt8] {
        var out = HTTP2Frame(.settings, payload: [0, 5, 0, 0, 0x40, 0]).encoded()
        out += HTTP2Frame(.ping, payload: [1, 2, 3, 4, 5, 6, 7, 8]).encoded()
        if let body {
            out += HTTP2Frame(.headers, flags: HTTP2Frame.endHeaders, stream: 1, payload: HPACK.encode([(":status", "200"), ("content-type", "application/grpc")])).encoded()
            let framed = GRPCUnaryCall.framed(body)
            // Split across two frames, the first padded.
            out += HTTP2Frame(.data, flags: HTTP2Frame.padded, stream: 1, payload: [2] + framed[0..<3] + [0, 0]).encoded()
            out += HTTP2Frame(.data, stream: 1, payload: Array(framed[3...])).encoded()
        }
        var trailers = [("grpc-status", "\(status)")]
        if !message.isEmpty { trailers.append(("grpc-message", message)) }
        if body == nil { trailers.insert((":status", "200"), at: 0) }
        out += HTTP2Frame(.headers, flags: HTTP2Frame.endHeaders | HTTP2Frame.endStream, stream: 1, payload: HPACK.encode(trailers)).encoded()
        return out
    }

    func testACallReadsTheAnswerAndAcknowledges() throws {
        var call = GRPCUnaryCall(authority: "localhost:31416", path: "/ptsl.PTSL/SendGrpcRequest", message: Array("hello".utf8))
        let opening = try call.opening()
        XCTAssertEqual(Array(opening.prefix(24)), GRPCUnaryCall.preface)
        let server = serverFrames(status: 0, body: Array("answer".utf8))
        // Byte by byte, to cover frames that arrive in pieces.
        var replies: [UInt8] = []
        for b in server { replies += try call.receive([b]) }
        XCTAssertTrue(call.finished)
        XCTAssertEqual(String(decoding: try call.response(), as: UTF8.self), "answer")
        // A settings ACK and a ping ACK went back.
        let (ack, n) = HTTP2Frame.parse(replies[...])!
        XCTAssertEqual(ack.kind, .settings); XCTAssertTrue(ack.has(HTTP2Frame.ack))
        XCTAssertEqual(HTTP2Frame.parse(replies[n...])?.0.kind, .ping)
    }

    func testStatusErrorsAndTrailersOnly() throws {
        var call = GRPCUnaryCall(authority: "h", path: "/p", message: [])
        _ = try call.receive(serverFrames(status: 14, message: "Pro%20Tools%20isn't%20ready", body: nil))
        XCTAssertThrowsError(try call.response()) { XCTAssertEqual($0 as? GRPCError, .status(code: 14, message: "Pro Tools isn't ready")) }
        var reset = GRPCUnaryCall(authority: "h", path: "/p", message: [])
        XCTAssertThrowsError(try reset.receive(HTTP2Frame(.rstStream, stream: 1, payload: [0, 0, 0, 2]).encoded()))
    }

    func testRequestsTooBigForOneWindowAreRefused() {
        let call = GRPCUnaryCall(authority: "h", path: "/p", message: [UInt8](repeating: 0, count: 70_000))
        XCTAssertThrowsError(try call.opening())
    }

    func testProtobufRoundTrip() throws {
        var w = ProtoWriter()
        w.int(1, 300); w.string(2, "{\"a\":1}"); w.bool(3, true); w.int(4, 0); w.int(5, -1)
        var inner = ProtoWriter(); inner.string(1, "x")
        w.message(6, inner.bytes)
        let m = try ProtoMessage(w.bytes)
        XCTAssertEqual(m.int(1), 300)
        XCTAssertEqual(m.string(2), "{\"a\":1}")
        XCTAssertTrue(m.bool(3))
        XCTAssertNil(m.fields[4]) // defaults stay out
        XCTAssertEqual(m.int(5), -1)
        XCTAssertEqual(try m.message(6)?.string(1), "x")
        XCTAssertThrowsError(try ProtoMessage([0x0a, 0x05, 0x01]))
    }
}

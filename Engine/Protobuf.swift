import Foundation

/// Just enough Protocol Buffers for small request and answer envelopes: varints, enums, booleans and strings.
public struct ProtoWriter: Sendable {
    public private(set) var bytes: [UInt8] = []
    public init() {}

    public mutating func varint(_ field: Int, _ value: UInt64) {
        key(field, wire: 0); ProtoWriter.appendVarint(&bytes, value)
    }
    public mutating func int(_ field: Int, _ value: Int) {
        guard value != 0 else { return } // proto3 leaves defaults out
        varint(field, UInt64(bitPattern: Int64(value)))
    }
    public mutating func bool(_ field: Int, _ value: Bool) { if value { varint(field, 1) } }
    public mutating func string(_ field: Int, _ value: String) {
        guard !value.isEmpty else { return }
        message(field, Array(value.utf8))
    }
    public mutating func message(_ field: Int, _ value: [UInt8]) {
        key(field, wire: 2); ProtoWriter.appendVarint(&bytes, UInt64(value.count)); bytes += value
    }
    mutating func key(_ field: Int, wire: Int) { ProtoWriter.appendVarint(&bytes, UInt64(field << 3 | wire)) }

    static func appendVarint(_ out: inout [UInt8], _ value: UInt64) {
        var v = value
        while v >= 0x80 { out.append(UInt8(v & 0x7f | 0x80)); v >>= 7 }
        out.append(UInt8(v))
    }
}

/// Reads a message into its fields. Repeated fields keep every value, in order.
public struct ProtoMessage: Sendable {
    public enum Value: Equatable, Sendable { case varint(UInt64), bytes([UInt8]), fixed64(UInt64), fixed32(UInt32) }
    public private(set) var fields: [Int: [Value]] = [:]

    public init(_ b: [UInt8]) throws {
        var i = 0
        while i < b.count {
            let key = try ProtoMessage.varint(b, &i)
            let field = Int(key >> 3)
            switch key & 7 {
            case 0: fields[field, default: []].append(.varint(try ProtoMessage.varint(b, &i)))
            case 1:
                guard i + 8 <= b.count else { throw ProtoMessage.short }
                fields[field, default: []].append(.fixed64(b[i..<(i + 8)].reversed().reduce(0) { $0 << 8 | UInt64($1) })); i += 8
            case 2:
                let n = Int(try ProtoMessage.varint(b, &i))
                guard n >= 0, i + n <= b.count else { throw ProtoMessage.short }
                fields[field, default: []].append(.bytes(Array(b[i..<(i + n)]))); i += n
            case 5:
                guard i + 4 <= b.count else { throw ProtoMessage.short }
                fields[field, default: []].append(.fixed32(b[i..<(i + 4)].reversed().reduce(0) { $0 << 8 | UInt32($1) })); i += 4
            default: throw GRPCError.protocolError("the answer uses protobuf wire type \(key & 7)")
            }
        }
    }

    static let short = GRPCError.protocolError("the answer's protobuf message was cut short")

    static func varint(_ b: [UInt8], _ i: inout Int) throws -> UInt64 {
        var value: UInt64 = 0, shift: UInt64 = 0
        while true {
            guard i < b.count, shift < 64 else { throw short }
            let byte = b[i]; i += 1
            value |= UInt64(byte & 0x7f) << shift
            if byte & 0x80 == 0 { return value }
            shift += 7
        }
    }

    public func int(_ field: Int) -> Int {
        if case .varint(let v)? = fields[field]?.last { return Int(Int64(bitPattern: v)) }
        return 0
    }
    public func bool(_ field: Int) -> Bool { int(field) != 0 }
    public func bytes(_ field: Int) -> [UInt8]? {
        if case .bytes(let v)? = fields[field]?.last { return v }
        return nil
    }
    public func string(_ field: Int) -> String { bytes(field).map { String(decoding: $0, as: UTF8.self) } ?? "" }
    public func message(_ field: Int) throws -> ProtoMessage? { try bytes(field).map(ProtoMessage.init) }
}

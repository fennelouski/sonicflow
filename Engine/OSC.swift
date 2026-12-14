import Foundation

/// Open Sound Control 1.0 messages: address, type tags and int32/float32/string/blob/true/false arguments.
public struct OSCMessage: Hashable, Sendable {
    public enum Argument: Hashable, Sendable {
        case int(Int32), float(Float), string(String), blob(Data), bool(Bool)
    }
    public var address: String
    public var arguments: [Argument]

    public init(_ address: String, _ arguments: [Argument] = []) { self.address = address; self.arguments = arguments }

    public func encoded() -> Data {
        var d = Data()
        d.append(Self.padded(address))
        var tags = ","
        for a in arguments {
            switch a {
            case .int: tags += "i"
            case .float: tags += "f"
            case .string: tags += "s"
            case .blob: tags += "b"
            case .bool(let b): tags += b ? "T" : "F"
            }
        }
        d.append(Self.padded(tags))
        for a in arguments {
            switch a {
            case .int(let i): d.append(contentsOf: withUnsafeBytes(of: i.bigEndian, Array.init))
            case .float(let f): d.append(contentsOf: withUnsafeBytes(of: f.bitPattern.bigEndian, Array.init))
            case .string(let s): d.append(Self.padded(s))
            case .blob(let b):
                d.append(contentsOf: withUnsafeBytes(of: Int32(b.count).bigEndian, Array.init))
                d.append(b)
                d.append(Data(repeating: 0, count: (4 - b.count % 4) % 4))
            case .bool: break
            }
        }
        return d
    }

    public static func decode(_ data: Data) -> OSCMessage? {
        let bytes = [UInt8](data)
        var i = 0
        func readString() -> String? {
            guard let end = bytes[i...].firstIndex(of: 0) else { return nil }
            let s = String(decoding: bytes[i..<end], as: UTF8.self)
            i = (end + 4) & ~3
            return s
        }
        func readInt() -> Int32? {
            guard i + 4 <= bytes.count else { return nil }
            let v = Int32(bitPattern: UInt32(bytes[i]) << 24 | UInt32(bytes[i + 1]) << 16 | UInt32(bytes[i + 2]) << 8 | UInt32(bytes[i + 3]))
            i += 4
            return v
        }
        guard let address = readString(), address.hasPrefix("/") else { return nil }
        guard i < bytes.count else { return OSCMessage(address) }
        guard let tags = readString(), tags.hasPrefix(",") else { return OSCMessage(address) }
        var args: [Argument] = []
        for t in tags.dropFirst() {
            switch t {
            case "i": guard let v = readInt() else { return nil }; args.append(.int(v))
            case "f": guard let v = readInt() else { return nil }; args.append(.float(Float(bitPattern: UInt32(bitPattern: v))))
            case "s": guard let s = readString() else { return nil }; args.append(.string(s))
            case "b":
                guard let n = readInt(), n >= 0, i + Int(n) <= bytes.count else { return nil }
                args.append(.blob(Data(bytes[i..<i + Int(n)]))); i = (i + Int(n) + 3) & ~3
            case "T": args.append(.bool(true))
            case "F": args.append(.bool(false))
            default: return nil
            }
        }
        return OSCMessage(address, args)
    }

    static func padded(_ s: String) -> Data {
        var d = Data(s.utf8)
        d.append(0)
        while d.count % 4 != 0 { d.append(0) }
        return d
    }

    /// Converts JSON step arguments: integers become int32, other numbers float32.
    /// `types` gives each argument's OSC type in order, such as "if": `i` int32, `f` float32, `s` string,
    /// `T`/`F` true/false. A number typed as text, such as a rendered "{{surfaceValue}}", becomes a number.
    /// Arguments past the end of `types`, or typed `-`, are converted as above.
    public static func arguments(from json: JSONValue?, types: String? = nil) -> [Argument] {
        let list = json?.arrayValue ?? (json.map { [$0] } ?? [])
        let tags = Array(types ?? "")
        return list.enumerated().compactMap { i, v -> Argument? in
            let number: Double? = v.doubleValue ?? v.stringValue.flatMap { Double($0.trimmingCharacters(in: .whitespaces)) }
            switch i < tags.count ? tags[i] : "-" {
            case "i": return number.map { .int(Int32(clamping: Int(($0).rounded()))) }
            case "f": return number.map { .float(Float($0)) }
            case "s": return .string(v.stringValue ?? number.map { $0.rounded() == $0 ? String(Int($0)) : String($0) } ?? v.boolValue.map { String($0) } ?? "")
            case "T", "F": return .bool(v.boolValue ?? (number.map { $0 != 0 }) ?? (v.stringValue.map { ["true", "yes", "on"].contains($0.lowercased()) }) ?? false)
            default: return defaultArgument(v)
            }
        }
    }

    static func defaultArgument(_ v: JSONValue) -> Argument? {
        switch v {
        case .number(let n): return n.rounded() == n && abs(n) < 2_147_483_647 ? .int(Int32(n)) : .float(Float(n))
        case .string(let s): return .string(s)
        case .bool(let b): return .bool(b)
        default: return nil
        }
    }
}

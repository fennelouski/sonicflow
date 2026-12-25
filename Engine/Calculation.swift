import Foundation

/// The arithmetic behind the Calculate step: numbers, variables, + - * / %, parentheses, and
/// min, max, round, floor, ceil, abs and clamp. Small on purpose: anything more is a script.
public enum Calculation {
    public struct Failure: Error, Equatable, CustomStringConvertible {
        public var description: String
    }

    /// Evaluates `text`. `value` gives a variable's number, such as `tempo` or `surfaceValue`, or nil if it has none.
    public static func evaluate(_ text: String, value: @escaping (String) -> Double?) throws -> Double {
        var p = Parser(chars: Array(text), value: value)
        p.skipSpace()
        guard !p.atEnd else { throw Failure(description: "The calculation is empty.") }
        let v = try p.sum()
        p.skipSpace()
        guard p.atEnd else { throw Failure(description: "Didn't understand \"\(String(p.chars[p.i...]))\" in \(text).") }
        guard v.isFinite else { throw Failure(description: "\(text) doesn't give a number.") }
        return v
    }

    /// A whole number with zeros in front, such as 7 as "07" for 2 digits, for names like "Take 07".
    /// A number with a fraction is rounded first; a minus sign goes before the zeros.
    public static func padded(_ v: Double, digits: Int) -> String {
        let n = Int(v.rounded())
        let s = String(abs(n))
        return (n < 0 ? "-" : "") + String(repeating: "0", count: max(0, digits - s.count)) + s
    }

    /// The name with its last number one higher, keeping its zeros: "Mix v12" gives "Mix v13", "Take 07" gives "Take 08",
    /// "Take 099" gives "Take 100". A file extension is left alone, so "Mix v3.wav" gives "Mix v4.wav". A name with no
    /// number gets " 2" (or `start`) on the end, before any extension.
    public static func nextNumber(_ text: String, start: Int = 2) -> String {
        let ext = text.range(of: #"\.[A-Za-z][A-Za-z0-9]{0,5}$"#, options: .regularExpression)
        let stem = ext.map { String(text[..<$0.lowerBound]) } ?? text
        let tail = ext.map { String(text[$0]) } ?? ""
        guard let r = stem.range(of: #"[0-9]+(?=[^0-9]*$)"#, options: .regularExpression) else {
            return stem + " \(start)" + tail
        }
        let digits = String(stem[r])
        let next = (Int(digits) ?? 0) + 1
        return String(stem[..<r.lowerBound]) + padded(Double(next), digits: digits.count) + String(stem[r.upperBound...]) + tail
    }

    /// The variable names a calculation reads without braces, first part only: "clamp(track.count - 1, 0, max)"
    /// gives ["track", "max"]. Function names, numbers and names in {{ }} (checked as placeholders) are left out.
    public static func names(in text: String) -> [String] {
        let bare = text.replacingOccurrences(of: #"\{\{[^}]*\}\}"#, with: " ", options: .regularExpression)
        let chars = Array(bare)
        var out: [String] = [], i = 0
        while i < chars.count {
            let c = chars[i]
            if c.isNumber || c == "." {
                while i < chars.count && (chars[i].isNumber || chars[i] == ".") { i += 1 }
                continue
            }
            guard c.isLetter || c == "_" else { i += 1; continue }
            let start = i
            while i < chars.count && (chars[i].isLetter || chars[i].isNumber || chars[i] == "_" || chars[i] == ".") { i += 1 }
            var j = i
            while j < chars.count && chars[j].isWhitespace { j += 1 }
            if j < chars.count && chars[j] == "(" { continue }
            let name = String(chars[start..<i]).split(separator: ".").first.map(String.init) ?? ""
            if !name.isEmpty && !out.contains(name) { out.append(name) }
        }
        return out
    }

    /// A variable's value as a number: numbers, numeric text such as "120.5", and true (1) or false (0).
    public static func number(_ v: JSONValue?) -> Double? {
        switch v {
        case .number(let n)?: return n
        case .string(let s)?: return Double(s.trimmingCharacters(in: .whitespaces))
        case .bool(let b)?: return b ? 1 : 0
        default: return nil
        }
    }

    struct Parser {
        let chars: [Character]
        var i = 0
        let value: (String) -> Double?

        init(chars: [Character], value: @escaping (String) -> Double?) { self.chars = chars; self.value = value }

        var atEnd: Bool { i >= chars.count }
        mutating func skipSpace() { while !atEnd && chars[i].isWhitespace { i += 1 } }
        mutating func take(_ c: Character) -> Bool {
            skipSpace()
            if !atEnd && chars[i] == c { i += 1; return true }
            return false
        }

        mutating func sum() throws -> Double {
            var v = try product()
            while true {
                if take("+") { v += try product() }
                else if take("-") { v -= try product() }
                else { return v }
            }
        }

        mutating func product() throws -> Double {
            var v = try unary()
            while true {
                if take("*") { v *= try unary() }
                else if take("/") {
                    let d = try unary()
                    guard d != 0 else { throw Failure(description: "Can't divide by zero.") }
                    v /= d
                } else if take("%") {
                    let d = try unary()
                    guard d != 0 else { throw Failure(description: "Can't divide by zero.") }
                    v = v.truncatingRemainder(dividingBy: d)
                } else { return v }
            }
        }

        mutating func unary() throws -> Double {
            if take("-") { return -(try unary()) }
            if take("+") { return try unary() }
            return try primary()
        }

        mutating func primary() throws -> Double {
            skipSpace()
            guard !atEnd else { throw Failure(description: "The calculation ends too soon.") }
            if take("(") {
                let v = try sum()
                guard take(")") else { throw Failure(description: "A ( has no matching ).") }
                return v
            }
            // {{name}} reads the same as name, as in other steps; {{name ?? 1}} gives 1 when name isn't set.
            if chars[i] == "{", i + 1 < chars.count, chars[i + 1] == "{" {
                let start = i + 2
                var end = start
                while end + 1 < chars.count && !(chars[end] == "}" && chars[end + 1] == "}") { end += 1 }
                guard end + 1 < chars.count else { throw Failure(description: "A {{ has no matching }}.") }
                i = end + 2
                let inner = String(chars[start..<end])
                let parts = inner.components(separatedBy: "??").map { $0.trimmingCharacters(in: .whitespaces) }
                let name = parts[0]
                if let v = value(name) { return v }
                if parts.count > 1 {
                    guard let d = Double(parts[1]) else { throw Failure(description: "\(parts[1]) isn't a number, so it can't stand in for \(name).") }
                    return d
                }
                throw Failure(description: "\(name.isEmpty ? "{{}}" : name) has no number. Set it in an earlier step, or check its spelling.")
            }
            let c = chars[i]
            if c.isNumber || c == "." {
                let start = i
                while !atEnd && (chars[i].isNumber || chars[i] == ".") { i += 1 }
                let s = String(chars[start..<i])
                guard let v = Double(s) else { throw Failure(description: "\(s) isn't a number.") }
                return v
            }
            if c.isLetter || c == "_" {
                let start = i
                while !atEnd && (chars[i].isLetter || chars[i].isNumber || chars[i] == "_" || chars[i] == ".") { i += 1 }
                let name = String(chars[start..<i])
                if take("(") { return try call(name) }
                guard let v = value(name) else { throw Failure(description: "\(name) has no number. Set it in an earlier step, or check its spelling.") }
                return v
            }
            throw Failure(description: "Didn't understand \"\(c)\".")
        }

        mutating func call(_ name: String) throws -> Double {
            var args: [Double] = []
            if !take(")") {
                repeat { args.append(try sum()) } while take(",")
                guard take(")") else { throw Failure(description: "\(name)( has no matching ).") }
            }
            func need(_ n: Int) throws {
                guard args.count == n else { throw Failure(description: "\(name) takes \(n) number\(n == 1 ? "" : "s").") }
            }
            switch name.lowercased() {
            case "min": guard let m = args.min() else { throw Failure(description: "min needs numbers.") }; return m
            case "max": guard let m = args.max() else { throw Failure(description: "max needs numbers.") }; return m
            case "round":
                // round(x) to a whole number, round(x, 2) to two decimal places.
                guard args.count == 1 || args.count == 2 else { throw Failure(description: "round takes a number and, if you like, how many decimal places.") }
                let scale = pow(10, args.count == 2 ? args[1].rounded() : 0)
                return (args[0] * scale).rounded() / scale
            case "floor": try need(1); return args[0].rounded(.down)
            case "ceil": try need(1); return args[0].rounded(.up)
            case "abs": try need(1); return abs(args[0])
            case "clamp": try need(3); return Swift.min(Swift.max(args[0], args[1]), args[2])
            default: throw Failure(description: "There's no \(name)(). Use min, max, round, floor, ceil, abs or clamp.")
            }
        }
    }
}

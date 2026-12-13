import Foundation

/// Reads and writes command files. A macro is `<id>.json`. A script is `<id>.js` that starts with a
/// JSON header comment:
///
///     /* @command
///     { "id": "01J8Z3K9Q2", "name": "New vocal track", "app": "com.avid.ProTools" }
///     */
///     const pt = app("com.avid.ProTools");
public enum CommandFile {
    public static let scriptHeaderStart = "/* @command"

    public static func load(_ url: URL) throws -> Command {
        let data = try Data(contentsOf: url)
        let text = String(decoding: data, as: UTF8.self)
        return try parse(text, isScript: url.pathExtension.lowercased() == "js")
    }

    public static func parse(_ text: String, isScript: Bool) throws -> Command {
        if isScript {
            let (header, body) = try splitScript(text)
            return try Command(json: Migrations.migrate(header), source: body)
        }
        return try Command(json: Migrations.migrate(try JSONValue.decode(text)))
    }

    static func splitScript(_ text: String) throws -> (JSONValue, String) {
        let trimmed = text.drop(while: { $0.isWhitespace })
        guard trimmed.hasPrefix(scriptHeaderStart), let end = trimmed.range(of: "*/") else {
            throw FormatError.invalid("A script must start with a /* @command { … } */ header")
        }
        let jsonText = trimmed[trimmed.index(trimmed.startIndex, offsetBy: scriptHeaderStart.count)..<end.lowerBound]
        let header = try JSONValue.decode(String(jsonText))
        var body = String(trimmed[end.upperBound...])
        if body.hasPrefix("\n") { body.removeFirst() }
        return (header, body)
    }

    public static func serialize(_ command: Command) throws -> String {
        switch command.kind {
        case .macro:
            return try JSONValue.encodeString(command.toJSON()) + "\n"
        case .script(let source):
            let header = try JSONValue.encodeString(command.toJSON(includeSteps: false))
            return "\(scriptHeaderStart)\n\(header)\n*/\n\(source)"
        }
    }

    public static func fileName(for command: Command) -> String {
        command.id + (command.kind.isScript ? ".js" : ".json")
    }
}

/// `schemaVersion` at the top of each file drives migrations. Each entry upgrades version N to N+1.
public enum Migrations {
    public typealias Migration = (inout [String: JSONValue]) -> Void

    /// Index 0 upgrades schemaVersion 1 to 2, and so on. Empty while the format is at version 1.
    public static var steps: [Migration] = []

    public static var latest: Int { 1 + steps.count }

    public static func migrate(_ json: JSONValue) throws -> JSONValue {
        guard case .object(var o) = json else { return json }
        var v = o["schemaVersion"]?.intValue ?? 1
        if v > latest { throw FormatError.unsupportedSchema(v) }
        while v < latest {
            steps[v - 1](&o)
            v += 1
            o["schemaVersion"] = .number(Double(v))
        }
        return .object(o)
    }
}

/// Fills `{{name}}` placeholders from run variables. Dotted lookups (`{{track.name}}`) read nested objects.
public enum Template {
    public static func render(_ text: String, _ vars: [String: JSONValue]) -> String {
        guard text.contains("{{") else { return text }
        var out = ""
        var rest = Substring(text)
        while let open = rest.range(of: "{{") {
            out += rest[..<open.lowerBound]
            guard let close = rest[open.upperBound...].range(of: "}}") else {
                out += rest[open.lowerBound...]
                return out
            }
            let key = rest[open.upperBound..<close.lowerBound].trimmingCharacters(in: .whitespaces)
            out += lookup(key, vars)?.stringValue ?? lookup(key, vars)?.description ?? ""
            rest = rest[close.upperBound...]
        }
        return out + rest
    }

    /// `{{name}}`, `{{track.name}}`, or with a fallback for when the variable isn't set: `{{dialSteps ?? 1}}`.
    /// A fallback that reads as a number or true/false keeps that type; anything else is text.
    public static func lookup(_ key: String, _ vars: [String: JSONValue]) -> JSONValue? {
        if let q = key.range(of: "??") {
            let name = key[..<q.lowerBound].trimmingCharacters(in: .whitespaces)
            if let v = lookup(name, vars) { return v }
            let fallback = key[q.upperBound...].trimmingCharacters(in: .whitespaces)
            if let n = Double(fallback) { return .number(n) }
            if fallback == "true" || fallback == "false" { return .bool(fallback == "true") }
            var text = fallback
            if text.count >= 2, let f = text.first, f == text.last, f == "\"" || f == "'" { text = String(text.dropFirst().dropLast()) }
            return .string(text)
        }
        let parts = key.split(separator: ".").map(String.init)
        guard let first = parts.first, var v = vars[first] else { return nil }
        for p in parts.dropFirst() {
            if let i = Int(p), let a = v.arrayValue, a.indices.contains(i) { v = a[i] }
            else if let next = v[p] { v = next }
            else { return nil }
        }
        return v
    }

    /// Renders every string in a JSON tree. A string that is exactly one placeholder keeps the variable's type.
    public static func render(_ value: JSONValue, _ vars: [String: JSONValue], skipKeys: Set<String> = []) -> JSONValue {
        switch value {
        case .string(let s):
            let t = s.trimmingCharacters(in: .whitespaces)
            if t.hasPrefix("{{"), t.hasSuffix("}}"), t.dropFirst(2).dropLast(2).contains("{{") == false,
               let v = lookup(String(t.dropFirst(2).dropLast(2)).trimmingCharacters(in: .whitespaces), vars) {
                return v
            }
            return .string(render(s, vars))
        case .array(let a): return .array(a.map { render($0, vars) })
        case .object(let o):
            var r: [String: JSONValue] = [:]
            for (k, v) in o { r[k] = skipKeys.contains(k) ? v : render(v, vars) }
            return .object(r)
        default: return value
        }
    }
}

/// Compares dotted version strings against constraints like ">=2024.3".
public enum VersionRequirement {
    public static func satisfies(_ version: String, _ constraint: String) -> Bool {
        let c = constraint.trimmingCharacters(in: .whitespaces)
        for clause in c.split(separator: ",") {
            let s = clause.trimmingCharacters(in: .whitespaces)
            let ops = [">=", "<=", "==", ">", "<", "="]
            let op = ops.first { s.hasPrefix($0) } ?? "="
            let rhs = String(s.dropFirst(s.hasPrefix(op) ? op.count : 0)).trimmingCharacters(in: .whitespaces)
            let r = compare(version, rhs)
            let ok: Bool
            switch op {
            case ">=": ok = r >= 0
            case "<=": ok = r <= 0
            case ">": ok = r > 0
            case "<": ok = r < 0
            default: ok = r == 0
            }
            if !ok { return false }
        }
        return true
    }

    /// True when every clause is an optional operator followed by a dotted version, such as ">=2024.10, <2026".
    public static func isValid(_ constraint: String) -> Bool {
        let clauses = constraint.split(separator: ",", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
        guard !clauses.isEmpty else { return false }
        return clauses.allSatisfy { c in
            let rhs = c.drop(while: { "<>=".contains($0) }).trimmingCharacters(in: .whitespaces)
            return !rhs.isEmpty && rhs.allSatisfy { $0.isNumber || $0 == "." } && rhs.first!.isNumber
        }
    }

    /// Negative if a < b, zero if equal, positive if a > b. Missing parts count as zero.
    public static func compare(_ a: String, _ b: String) -> Int {
        func parts(_ s: String) -> [Int] {
            s.split(whereSeparator: { !$0.isNumber }).map { Int($0) ?? 0 }
        }
        let pa = parts(a), pb = parts(b)
        for i in 0..<max(pa.count, pb.count) {
            let x = i < pa.count ? pa[i] : 0, y = i < pb.count ? pb[i] : 0
            if x != y { return x < y ? -1 : 1 }
        }
        return 0
    }
}

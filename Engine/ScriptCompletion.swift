import Foundation

/// Completions for the script editor, read from the script API's type definitions
/// (ScriptAPI/types/automation.d.ts), so the editor offers exactly what the API declares.
public struct ScriptCompletion: Hashable, Sendable {
    public enum Kind: String, Sendable { case function, object, method, property, input }
    public var name: String
    /// What to insert: `name(` for calls, `name` otherwise.
    public var insert: String
    /// The signature, such as `button(label: string): Control`.
    public var signature: String
    /// The doc comment above it, if any.
    public var doc: String?
    public var kind: Kind
    /// The type a call or property gives, such as "Control", for completing after the next dot.
    var returns: String?
}

public struct ScriptCompletionIndex: Sendable {
    var globals: [String: ScriptCompletion] = [:]
    /// Interface or declared-object name → its members.
    var members: [String: [ScriptCompletion]] = [:]
    /// Top-level names of the script API, such as `ui` and `proTools`, for the editor's colours.
    public var globalNames: Set<String> { Set(globals.keys) }

    public init(definitions: String) {
        var interfaces: [String: (extends: [String], members: [ScriptCompletion])] = [:]
        var current: String?
        var currentExtends: [String] = []
        var currentMembers: [ScriptCompletion] = []
        var doc: String?
        var docLines: [String] = []
        var inDoc = false

        func finish() {
            if let c = current { interfaces[c] = (currentExtends, currentMembers) }
            current = nil; currentExtends = []; currentMembers = []
        }

        for raw in definitions.components(separatedBy: "\n") {
            let line = raw.trimmingCharacters(in: .whitespaces)
            // Doc comments, one line (/** x */) or several.
            if line.hasPrefix("/**") {
                let body = line.dropFirst(3)
                if let end = body.range(of: "*/") {
                    doc = String(body[..<end.lowerBound]).trimmingCharacters(in: .whitespaces)
                } else { inDoc = true; docLines = [String(body).trimmingCharacters(in: .whitespaces)].filter { !$0.isEmpty } }
                continue
            }
            if inDoc {
                if line.hasPrefix("*/") || line.hasSuffix("*/") {
                    let rest = line.replacingOccurrences(of: "*/", with: "").trimmingCharacters(in: CharacterSet(charactersIn: "* "))
                    if !rest.isEmpty { docLines.append(rest) }
                    inDoc = false; doc = docLines.joined(separator: " ")
                } else {
                    let t = line.trimmingCharacters(in: CharacterSet(charactersIn: "* "))
                    if !t.isEmpty { docLines.append(t) }
                }
                continue
            }
            if line.hasPrefix("//") || line.isEmpty { continue }

            if line.hasPrefix("interface ") {
                finish()
                var decl = String(line.dropFirst("interface ".count))
                // A one-line interface, `interface PointOptions { a?: X; b?: Y }`: its members are on this line.
                var inline: String?
                if let open = decl.firstIndex(of: "{"), let close = decl.lastIndex(of: "}"), open < close {
                    inline = String(decl[decl.index(after: open)..<close])
                    decl = String(decl[..<open])
                }
                let head = decl.replacingOccurrences(of: "{", with: "")
                let parts = head.components(separatedBy: " extends ")
                current = parts[0].trimmingCharacters(in: .whitespaces)
                currentExtends = parts.count > 1 ? parts[1].split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) } : []
                doc = nil
                if let inline {
                    currentMembers = Self.splitMembers(inline).compactMap { Self.member($0, doc: nil) }
                    finish()
                }
                continue
            }
            if current != nil {
                if line.hasPrefix("}") { finish(); continue }
                if let m = Self.member(line, doc: doc) { currentMembers.append(m) }
                doc = nil
                continue
            }
            if line.hasPrefix("declare function ") {
                if let m = Self.member(String(line.dropFirst("declare function ".count)), doc: doc) {
                    globals[m.name] = ScriptCompletion(name: m.name, insert: m.insert, signature: m.signature, doc: m.doc, kind: .function, returns: m.returns)
                }
                doc = nil
                continue
            }
            if line.hasPrefix("declare const ") {
                let rest = line.dropFirst("declare const ".count)
                guard let colon = rest.firstIndex(of: ":") else { continue }
                let name = String(rest[..<colon]).trimmingCharacters(in: .whitespaces)
                var type = String(rest[rest.index(after: colon)...]).trimmingCharacters(in: .whitespaces)
                if type.hasSuffix(";") { type.removeLast() }
                // An object type written inline: list its members, on this line or the following ones.
                if let open = type.firstIndex(of: "{") {
                    let inline = type[type.index(after: open)...]
                    let objMembers = Self.splitMembers(String(inline)).compactMap { Self.member($0, doc: nil) }
                    members[name, default: []] += objMembers
                    if !type.contains("}") { current = name; currentExtends = []; currentMembers = members[name] ?? [] ; members[name] = nil }
                }
                // A named interface, such as `declare const proTools: ProTools`, completes with that interface's members.
                let named = type.allSatisfy { $0.isLetter || $0.isNumber || $0 == "_" } && !type.isEmpty
                globals[name] = ScriptCompletion(name: name, insert: name, signature: "\(name): \(type.count > 60 ? String(type.prefix(57)) + "…" : type)",
                                                 doc: doc, kind: .object, returns: named ? type : name)
                doc = nil
                continue
            }
            if line.hasPrefix("};") || line.hasPrefix("}") { finish(); continue }
        }
        finish()

        // Resolve `extends`, so App lists ControlFinder's members too.
        func all(_ name: String, seen: Set<String> = []) -> [ScriptCompletion] {
            guard let i = interfaces[name], !seen.contains(name) else { return [] }
            var out = i.members
            for e in i.extends { out += all(e, seen: seen.union([name])).filter { m in !out.contains { $0.name == m.name } } }
            return out
        }
        for name in interfaces.keys { members[name] = all(name) }
    }

    /// Splits `a(): X; b(y: Y): Z` into members, ignoring `;` inside brackets.
    static func splitMembers(_ s: String) -> [String] {
        var out: [String] = [], cur = "", depth = 0
        for ch in s {
            if "({<[".contains(ch) { depth += 1 }
            if ")}>]".contains(ch) { depth -= 1 }
            if ch == ";" && depth == 0 { out.append(cur); cur = ""; continue }
            if depth < 0 { break }
            cur.append(ch)
        }
        out.append(cur)
        return out.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    /// One member line: `button(label: string): Control;` or `readonly title: string;`.
    static func member(_ line: String, doc: String?) -> ScriptCompletion? {
        var l = line.trimmingCharacters(in: .whitespaces)
        if l.hasSuffix(";") { l.removeLast() }
        if l.hasPrefix("readonly ") { l = String(l.dropFirst("readonly ".count)) }
        let nameEnd = l.firstIndex { !($0.isLetter || $0.isNumber || $0 == "_") } ?? l.endIndex
        let name = String(l[..<nameEnd])
        guard !name.isEmpty else { return nil }
        var rest = l[nameEnd...]
        // A generic method, such as withCounter<T>(…): the type parameters don't change what's completed.
        if rest.hasPrefix("<"), let gt = rest.firstIndex(of: ">") { rest = rest[rest.index(after: gt)...] }
        if rest.hasPrefix("(") {
            // Find the matching ")" for the parameters, then the return type.
            var depth = 0, close = rest.startIndex
            for i in rest.indices {
                if rest[i] == "(" { depth += 1 }
                if rest[i] == ")" { depth -= 1; if depth == 0 { close = i; break } }
            }
            let after = rest[rest.index(after: close)...].trimmingCharacters(in: .whitespaces)
            let ret = after.hasPrefix(":") ? after.dropFirst().trimmingCharacters(in: .whitespaces) : nil
            return ScriptCompletion(name: name, insert: name + "(", signature: l, doc: doc, kind: .method, returns: ret.map(Self.unwrap))
        }
        if rest.hasPrefix(":") || rest.hasPrefix("?:") {
            let type = rest.drop { $0 == "?" || $0 == ":" }.trimmingCharacters(in: .whitespaces)
            return ScriptCompletion(name: name, insert: name, signature: l, doc: doc, kind: .property, returns: Self.unwrap(type))
        }
        return nil
    }

    /// The type to complete after: `Promise<Control>` gives Control, since scripts await it.
    static func unwrap(_ type: String) -> String {
        var t = type.trimmingCharacters(in: .whitespaces)
        if t.hasPrefix("Promise<"), t.hasSuffix(">") { t = String(t.dropFirst(8).dropLast()) }
        return t
    }

    // MARK: Completing

    /// Suggestions for the text before the cursor. `inputs` are the command's input keys, for `input.`.
    public func complete(_ textBeforeCursor: String, inputs: [String] = []) -> [ScriptCompletion] {
        let (chain, partial) = Self.parseChain(textBeforeCursor)
        let lower = partial.lowercased()
        let pool: [ScriptCompletion]
        if chain.isEmpty {
            pool = globals.values.sorted { $0.name < $1.name }
        } else if chain == ["input"] {
            pool = inputs.map { ScriptCompletion(name: $0, insert: $0, signature: "input.\($0)", doc: "This command's input.", kind: .input) }
        } else {
            guard let type = resolve(chain) else { return [] }
            pool = members[type] ?? []
        }
        let hits = pool.filter { lower.isEmpty || $0.name.lowercased().hasPrefix(lower) }
        // Exact-case prefix first, then the rest, each in declaration (or name) order.
        return hits.filter { $0.name.hasPrefix(partial) } + hits.filter { !$0.name.hasPrefix(partial) }
    }

    /// The type a chain like ["app", "window", "button"] ends at.
    func resolve(_ chain: [String]) -> String? {
        guard let first = chain.first, let root = globals[first] else { return nil }
        var type = root.returns
        for name in chain.dropFirst() {
            guard let t = type, let m = members[t]?.first(where: { $0.name == name }) else { return nil }
            type = m.returns
        }
        return type
    }

    /// Splits the end of the text into the chain of names before the last dot and the partial name after it.
    /// `await app("x").window("Edit: *").bu` gives (["app", "window"], "bu"). Call arguments are skipped.
    static func parseChain(_ text: String) -> (chain: [String], partial: String) {
        let chars = Array(text)
        var i = chars.count
        func isIdent(_ c: Character) -> Bool { c.isLetter || c.isNumber || c == "_" || c == "$" }
        var start = i
        while start > 0, isIdent(chars[start - 1]) { start -= 1 }
        let partial = String(chars[start..<i])
        i = start
        var chain: [String] = []
        while i > 0, chars[i - 1] == "." {
            i -= 1
            // Skip whitespace, then a call's arguments if there are any.
            while i > 0, chars[i - 1] == " " || chars[i - 1] == "\n" { i -= 1 }
            if i > 0, chars[i - 1] == ")" {
                var depth = 0
                var inString: Character?
                var j = i - 1
                while j >= 0 {
                    let c = chars[j]
                    if let q = inString { if c == q && (j == 0 || chars[j - 1] != "\\") { inString = nil } }
                    else if c == "\"" || c == "'" || c == "`" { inString = c }
                    else if c == ")" { depth += 1 }
                    else if c == "(" { depth -= 1; if depth == 0 { break } }
                    j -= 1
                }
                guard j >= 0 else { return ([], partial) }
                i = j
            }
            var s = i
            while s > 0, isIdent(chars[s - 1]) { s -= 1 }
            guard s < i else { return ([], partial) }
            chain.insert(String(chars[s..<i]), at: 0)
            i = s
        }
        return (chain, partial)
    }
}

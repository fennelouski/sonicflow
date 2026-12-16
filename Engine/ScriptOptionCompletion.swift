import Foundation

/// Completions inside an options object, such as `pt.button("OK").click({ ti` → timeoutMs, and the help shown when
/// hovering a name in the script editor.
extension ScriptCompletionIndex {
    /// The option names a call's `{ … }` argument takes, filtered by the name being typed and leaving out ones already
    /// given. Nil when the cursor isn't where an option name goes, so the editor falls back to `complete`.
    public func optionKeys(_ textBeforeCursor: String) -> [ScriptCompletion]? {
        let chars = Array(textBeforeCursor)
        // Open brackets still unclosed at the cursor, skipping strings.
        var stack: [(Character, Int)] = []
        var quote: Character?
        var i = 0
        while i < chars.count {
            let c = chars[i]
            if let q = quote {
                if c == "\\" { i += 2; continue }
                if c == q { quote = nil }
            } else if c == "\"" || c == "'" || c == "`" {
                quote = c
            } else if "({[".contains(c) {
                stack.append((c, i))
            } else if ")}]".contains(c) {
                if !stack.isEmpty { stack.removeLast() }
            }
            i += 1
        }
        guard quote == nil, stack.count >= 2, stack[stack.count - 1].0 == "{", stack[stack.count - 2].0 == "(" else { return nil }
        let brace = stack[stack.count - 1].1, paren = stack[stack.count - 2].1
        // The brace must be an argument of its own: right after "(" or ",".
        let beforeBrace = String(chars[(paren + 1)..<brace]).trimmingCharacters(in: .whitespacesAndNewlines)
        guard beforeBrace.isEmpty || beforeBrace.hasSuffix(",") else { return nil }
        // Where the cursor is inside the braces: only where a name goes, after "{" or ",".
        let inside = String(chars[(brace + 1)...])
        var partialStart = inside.endIndex
        while partialStart > inside.startIndex {
            let p = inside[inside.index(before: partialStart)]
            guard p.isLetter || p.isNumber || p == "_" || p == "$" else { break }
            partialStart = inside.index(before: partialStart)
        }
        let partial = String(inside[partialStart...])
        let lead = inside[..<partialStart].trimmingCharacters(in: .whitespacesAndNewlines)
        guard lead.isEmpty || lead.hasSuffix(",") else { return nil }
        // Which argument the object is: commas at the top level between "(" and "{".
        var index = 0, depth = 0
        for c in chars[(paren + 1)..<brace] {
            if "({[".contains(c) { depth += 1 } else if ")}]".contains(c) { depth -= 1 } else if c == ",", depth == 0 { index += 1 }
        }
        // The call: its name and signature, as completion knows it.
        let callee = String(chars[..<paren])
        let (_, name) = Self.parseChain(callee)
        guard !name.isEmpty, let call = complete(callee).first(where: { $0.name == name }) else { return nil }
        let params = Self.parameters(call.signature)
        guard index < params.count, let colon = params[index].firstIndex(of: ":") else { return nil }
        let type = params[index][params[index].index(after: colon)...].trimmingCharacters(in: .whitespaces)
        var keys: [ScriptCompletion] = []
        for part in Self.splitTopLevel(type, on: "&") {
            let p = part.trimmingCharacters(in: .whitespaces)
            if p.hasPrefix("{") {
                let body = String(p.dropFirst().dropLast(p.hasSuffix("}") ? 1 : 0))
                keys += Self.splitMembers(body).compactMap { Self.member($0, doc: nil) }
            } else if let m = members[p] {
                keys += m
            }
        }
        // Names already given in these braces, at their top level.
        var given = Set<String>()
        var d = 0, word = ""
        for c in inside[..<partialStart] {
            if "({[".contains(c) { d += 1; word = ""; continue }
            if ")}]".contains(c) { d -= 1; word = ""; continue }
            if d == 0, c.isLetter || c.isNumber || c == "_" { word.append(c); continue }
            if d == 0, c == ":", !word.isEmpty { given.insert(word) }
            if c != " " { word = "" }
        }
        let lower = partial.lowercased()
        var seen = Set<String>()
        return keys.filter { k in
            !given.contains(k.name) && (lower.isEmpty || k.name.lowercased().hasPrefix(lower)) && seen.insert(k.name).inserted
        }
    }

    /// What hovering a name shows: its signature and doc, given the text up to the end of the name.
    public func hover(_ textThroughName: String) -> String? {
        let (_, name) = Self.parseChain(textThroughName)
        guard !name.isEmpty, let hit = complete(textThroughName).first(where: { $0.name == name }) else { return nil }
        return hit.doc.map { hit.signature + "\n" + $0 } ?? hit.signature
    }

    /// The parameters in a signature such as `click(x: number, options?: PointOptions): Promise<boolean>`.
    static func parameters(_ signature: String) -> [String] {
        guard let open = signature.firstIndex(of: "(") else { return [] }
        var depth = 0, close = signature.endIndex
        for i in signature[open...].indices {
            if signature[i] == "(" { depth += 1 }
            if signature[i] == ")" { depth -= 1; if depth == 0 { close = i; break } }
        }
        guard close != signature.endIndex else { return [] }
        return splitTopLevel(String(signature[signature.index(after: open)..<close]), on: ",")
            .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    /// Splits on a separator outside brackets.
    static func splitTopLevel(_ s: String, on sep: Character) -> [String] {
        var out: [String] = [], cur = "", depth = 0
        for c in s {
            if "({<[".contains(c) { depth += 1 }
            if ")}>]".contains(c) { depth -= 1 }
            if c == sep, depth == 0 { out.append(cur); cur = ""; continue }
            cur.append(c)
        }
        out.append(cur)
        return out
    }
}

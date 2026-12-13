import Foundation

/// Finds calls in a script that can't work, before it runs: a method the API doesn't have (`keys.pres`),
/// an `action("…")` name that isn't an action, and `input.x` for an input the command doesn't ask for.
/// Local variables and SoundFlow's `sf` are left alone, since their types aren't known here.
public enum ScriptCheck {
    public struct Problem: Equatable, Sendable, CustomStringConvertible {
        public var line: Int
        public var message: String
        public var description: String { "script line \(line): \(message)" }
    }

    public static func check(_ source: String, index: ScriptCompletionIndex, actions: Set<String>, inputs: [String]?) -> [Problem] {
        var out: [Problem] = []
        let code = blankStringsAndComments(source)
        let codeLines = code.components(separatedBy: "\n")
        let rawLines = source.components(separatedBy: "\n")
        for (n, line) in codeLines.enumerated() {
            let raw = n < rawLines.count ? rawLines[n] : line
            // Text before each line, so a chain that starts on an earlier line still resolves.
            let before = codeLines[0..<n].joined(separator: "\n") + (n > 0 ? "\n" : "")
            for m in matches(#"\.([A-Za-z_$][A-Za-z0-9_$]*)"#, in: line) {
                let name = m.name
                let prefix = before + String(line.prefix(m.offset))
                let chain = ScriptCompletionIndex.parseChain(prefix + ".").chain
                guard !chain.isEmpty else { continue }
                if chain == ["input"] {
                    // input also holds per-Mac variables, which aren't known here, so only a near miss
                    // of an input's name (a likely typo) is reported.
                    if let inputs, !inputs.contains(name),
                       let near = inputs.first(where: { distance($0.lowercased(), name.lowercased()) <= max(1, min(2, $0.count / 4)) }) {
                        out.append(Problem(line: n + 1, message: "input.\(name) isn't one of this command's inputs. Did you mean \(near)?"))
                    }
                    continue
                }
                guard let type = index.resolve(chain), let members = index.members[type], !members.isEmpty else { continue }
                if !members.contains(where: { $0.name == name }) {
                    let near = members.map(\.name).filter { $0.lowercased().hasPrefix(String(name.lowercased().prefix(2))) }
                    out.append(Problem(line: n + 1, message: "\(chain.joined(separator: "…")).\(name) isn't part of the script API."
                        + (near.isEmpty ? "" : " Did you mean \(near.prefix(3).joined(separator: ", "))?")))
                }
            }
            // action("name", …) with a name in quotes.
            for m in matches(#"\baction\(\s*["']([A-Za-z0-9_.]+)["']"#, in: raw) where !actions.contains(m.name) {
                out.append(Problem(line: n + 1, message: "action(\"\(m.name)\") isn't a known action. See the actions reference."))
            }
        }
        return out
    }

    struct Match { var name: String; var offset: Int }

    static func matches(_ pattern: String, in line: String) -> [Match] {
        guard let re = try? NSRegularExpression(pattern: pattern) else { return [] }
        let ns = line as NSString
        return re.matches(in: line, range: NSRange(location: 0, length: ns.length)).compactMap { r in
            guard r.numberOfRanges > 1, r.range(at: 1).location != NSNotFound else { return nil }
            // The offset counts characters, as the Swift string prefix does; scripts are rarely outside the BMP.
            let utf16Offset = r.range.location
            let offset = String(ns.substring(to: utf16Offset)).count
            return Match(name: ns.substring(with: r.range(at: 1)), offset: offset)
        }
    }

    /// The same text with string contents and comments replaced by spaces, so line and column stay put.
    static func blankStringsAndComments(_ s: String) -> String {
        var out = ""
        var quote: Character?
        var lineComment = false, blockComment = false
        var prev: Character = " "
        let chars = Array(s)
        var i = 0
        while i < chars.count {
            let c = chars[i]
            let next: Character? = i + 1 < chars.count ? chars[i + 1] : nil
            if lineComment {
                if c == "\n" { lineComment = false; out.append(c) } else { out.append(" ") }
            } else if blockComment {
                if c == "*" && next == "/" { blockComment = false; out.append("  "); i += 2; prev = "/"; continue }
                out.append(c == "\n" ? "\n" : " ")
            } else if let q = quote {
                if c == q && prev != "\\" { quote = nil; out.append(c) }
                else { out.append(c == "\n" ? "\n" : " ") }
                // An escaped backslash doesn't escape the quote after it.
                prev = (c == "\\" && prev == "\\") ? " " : c
                i += 1
                continue
            } else if c == "/" && next == "/" {
                lineComment = true; out.append(" ")
            } else if c == "/" && next == "*" {
                blockComment = true; out.append("  "); i += 2; prev = "*"; continue
            } else if c == "\"" || c == "'" || c == "`" {
                quote = c; out.append(c)
            } else {
                out.append(c)
            }
            prev = c
            i += 1
        }
        return out
    }

    /// Edit distance between two short names.
    static func distance(_ a: String, _ b: String) -> Int {
        let a = Array(a), b = Array(b)
        if a.isEmpty { return b.count }
        if b.isEmpty { return a.count }
        var row = Array(0...b.count)
        for i in 1...a.count {
            var prev = row[0]; row[0] = i
            for j in 1...b.count {
                let cur = row[j]
                row[j] = min(row[j] + 1, row[j - 1] + 1, prev + (a[i - 1] == b[j - 1] ? 0 : 1))
                prev = cur
            }
        }
        return row[b.count]
    }
}

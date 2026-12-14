import Foundation

/// A place inside a command where searched-for text appears: a step's setting, or a line of a script.
public struct CodeHit: Equatable, Sendable {
    public var commandID: String
    public var commandName: String
    /// "Step 3 (Click menu item)" or "Line 12".
    public var location: String
    /// The setting or line that matched, shortened. Menu paths read as "Track > New…".
    public var snippet: String
}

extension Library {
    /// Finds text inside commands: every step's settings (menu paths, control labels, keys, shell text, file
    /// paths) and every line of scripts. Plain, case-insensitive matching, for "which of my commands click
    /// Bounce Mix…?" after a DAW renames a menu item.
    public func searchCode(_ query: String, limit: Int = 200) -> [CodeHit] {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return [] }
        var out: [CodeHit] = []
        for c in sortedCommands {
            switch c.kind {
            case .script(let source):
                for (i, line) in source.components(separatedBy: "\n").enumerated() where line.range(of: q, options: [.caseInsensitive, .diacriticInsensitive]) != nil {
                    out.append(CodeHit(commandID: c.id, commandName: c.name, location: "Line \(i + 1)", snippet: Self.shorten(line.trimmingCharacters(in: .whitespaces))))
                }
            case .macro:
                for (i, step) in c.allSteps.enumerated() {
                    let title = ActionCatalog.spec(step.action)?.title ?? step.action
                    for text in Self.texts(of: step) where text.range(of: q, options: [.caseInsensitive, .diacriticInsensitive]) != nil {
                        out.append(CodeHit(commandID: c.id, commandName: c.name, location: "Step \(i + 1) (\(title))", snippet: Self.shorten(text)))
                        break
                    }
                }
            }
            if out.count >= limit { break }
        }
        return Array(out.prefix(limit))
    }

    /// The readable text in a step's settings, leaving out its nested steps, which are searched on their own.
    static func texts(of step: Step) -> [String] {
        var out: [String] = []
        func walk(_ v: JSONValue) {
            switch v {
            case .string(let s): out.append(s)
            case .array(let items):
                let strings = items.compactMap(\.stringValue)
                if strings.count == items.count, !strings.isEmpty { out.append(strings.joined(separator: " > ")) }
                else { items.forEach(walk) }
            case .object(let o): for (_, x) in o.sorted(by: { $0.key < $1.key }) { walk(x) }
            default: break
            }
        }
        for (k, v) in step.json.sorted(by: { $0.key < $1.key }) where k != "action" && !Step.nestedKeys.contains(k) { walk(v) }
        return out
    }

    static func shorten(_ s: String, to n: Int = 120) -> String { s.count > n ? String(s.prefix(n - 1)) + "…" : s }
}

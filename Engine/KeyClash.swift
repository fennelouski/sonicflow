import Foundation

/// Commands in one pack that press the same key in the same app. Some apps give one key different jobs in
/// different views (Live's Cmd I inserts silence in Arrangement View and a scene in Session View); that's fine
/// when each command says which view it's for. Otherwise one of them is probably a mistake.
public enum KeyClash {
    public static func problems(_ commands: [Command]) -> [String] {
        var groups: [String: [Command]] = [:]
        for c in commands where !c.kind.isScript && c.steps.count == 1 {
            let s = c.steps[0].json
            guard s["action"]?.stringValue == "keys.press", let raw = s["key"]?.stringValue, !raw.contains("{{") else { continue }
            let key = KeyChord(parsing: raw)?.description ?? raw.lowercased()
            groups["\(c.app ?? "any app")\u{0}\(key)", default: []].append(c)
        }
        return groups.values.filter { $0.count > 1 && !$0.allSatisfy(namesView) }
            .map { g in
                let ids = g.map(\.id).sorted()
                let key = g[0].steps[0].json["key"]?.stringValue ?? ""
                return "\(ids.joined(separator: ", ")) all press \(key) in \(g[0].app ?? "any app"). Say in each one's description which view or mode it's for, or keep one."
            }
            .sorted()
    }

    static func namesView(_ c: Command) -> Bool {
        let text = (c.summary ?? "").lowercased()
        return text.contains(" view") || text.contains(" mode") || text.contains(" window")
    }
}

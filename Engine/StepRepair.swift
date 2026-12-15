import Foundation

/// "Fix this step": when a step can't find its control, the controls that are in the window and come closest to
/// it, and a way to point the step at one of them. SoundFlow sends people to its forum for this.
public enum StepRepair {
    /// Up to `limit` controls from `controls` that come closest to `wanted`, best first. A control fits by label
    /// (its letters in order, either way round, or the same first word), by identifier, or, for a target that has
    /// neither, by role. The same role ranks higher. Controls with neither a label nor an identifier are left out,
    /// since a step can't name them.
    public static func closest(to wanted: Target, among controls: [Target], limit: Int = 3) -> [Target] {
        let wantLabel = (wanted.label ?? "").replacingOccurrences(of: "*", with: "").replacingOccurrences(of: "?", with: "")
            .trimmingCharacters(in: .whitespaces)
        let wantRole = wanted.role.map(axRole)
        var seen = Set<String>()
        var scored: [(Target, Int)] = []
        for c in controls {
            let label = c.label?.trimmingCharacters(in: .whitespaces) ?? ""
            guard !label.isEmpty || !(c.identifier ?? "").isEmpty else { continue }
            let key = "\(c.role.map(axRole) ?? "")|\(label.lowercased())|\(c.identifier ?? "")"
            guard seen.insert(key).inserted else { continue }
            var score: Int?
            if let id = wanted.identifier, !id.isEmpty, let cid = c.identifier, !cid.isEmpty {
                if cid == id { score = 200 }
                else if let s = FuzzyMatch.score(id, cid) ?? FuzzyMatch.score(cid, id) { score = 60 + s }
            }
            if !wantLabel.isEmpty, !label.isEmpty {
                var s: Int?
                if let f = FuzzyMatch.score(wantLabel, label) { s = 100 + f }
                else if let f = FuzzyMatch.score(label, wantLabel) { s = 80 + f }
                else if sharesFirstWord(wantLabel, label) { s = 40 }
                if let s { score = max(score ?? 0, s) }
            }
            if score == nil, wantLabel.isEmpty, (wanted.identifier ?? "").isEmpty, let r = wantRole, c.role.map(axRole) == r {
                score = 10
            }
            guard var s = score else { continue }
            if let r = wantRole, c.role.map(axRole) == r { s += 60 }
            scored.append((c, s))
        }
        return scored.sorted { a, b in
            a.1 != b.1 ? a.1 > b.1 : (a.0.label ?? "").localizedCaseInsensitiveCompare(b.0.label ?? "") == .orderedAscending
        }.prefix(limit).map(\.0)
    }

    /// The step's target pointed at `control`: its role, label and identifier, keeping the window, the `within`
    /// and the value check. A saved path or match number described the old control, so they go.
    public static func retarget(_ wanted: Target, to control: Target) -> Target {
        var t = wanted
        t.role = control.role.map(friendlyRole) ?? wanted.role
        t.label = control.label.flatMap { $0.isEmpty ? nil : $0 }
        // An identifier is kept only when the step went by one, or when the control has no label to go by.
        t.identifier = (wanted.identifier != nil || t.label == nil) ? control.identifier : nil
        t.path = nil
        t.index = nil
        return t
    }

    /// The command with the failed step's target replaced, or nil when the step can't be told apart for sure.
    /// A top-level step is found by its number. A step inside a flow step (a failure at "3.2") is found by its
    /// target, when exactly one step in the command has it.
    public static func apply(_ replacement: Target, replacing wanted: Target, at stepIndex: String, in command: Command) -> Command? {
        var c = command
        let parts = stepIndex.split(separator: ".")
        if parts.count == 1, let n = Int(parts[0]), n >= 1 {
            var count = 0
            for i in c.steps.indices where !c.steps[i].disabled {
                count += 1
                guard count == n else { continue }
                guard c.steps[i].target == wanted else { break }
                c.steps[i].target = replacement
                return c
            }
        }
        var hits = 0
        let steps = replace(c.steps, wanted, replacement, &hits)
        guard hits == 1 else { return nil }
        c.steps = steps
        return c
    }

    private static func replace(_ steps: [Step], _ wanted: Target, _ replacement: Target, _ hits: inout Int) -> [Step] {
        steps.map { s in
            var s = s
            if s.target == wanted { s.target = replacement; hits += 1 }
            for key in Step.nestedKeys where s[key]?.arrayValue != nil {
                s[key] = .array(replace(s.nested(key), wanted, replacement, &hits).map { .object($0.json) })
            }
            return s
        }
    }

    /// One line per control for a failure card or report: "the Create Track button".
    public static func describe(_ control: Target) -> String {
        var c = control
        c.window = nil
        return c.plainDescription
    }

    /// "the Create Track button, the OK button and the Cancel button"
    public static func sentence(_ controls: [Target]) -> String {
        let parts = controls.map(describe)
        guard parts.count > 1 else { return parts.first ?? "" }
        return parts.dropLast().joined(separator: ", ") + " and " + parts.last!
    }

    static func axRole(_ role: String) -> String {
        let r = role.hasPrefix("AX") ? String(role.dropFirst(2)) : role
        return r.lowercased()
    }

    /// "AXButton" → "button", as steps are written. Roles without an alias are kept as they are.
    static func friendlyRole(_ role: String) -> String {
        guard role.hasPrefix("AX") else { return role }
        let r = String(role.dropFirst(2))
        return r.prefix(1).lowercased() + r.dropFirst()
    }

    static func sharesFirstWord(_ a: String, _ b: String) -> Bool {
        func first(_ s: String) -> String { MenuMatch.key(String(s.split(separator: " ").first ?? "")) }
        let fa = first(a), fb = first(b)
        return fa.count >= 3 && fa == fb
    }
}

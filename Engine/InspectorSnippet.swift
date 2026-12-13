import Foundation

/// Turns what the UI inspector found into a target, a step or a script line that will find the same control again.
public enum InspectorSnippet {
    /// One control between the window and the one under the pointer, outermost first.
    public struct Ancestor: Hashable, Sendable {
        public var role: String?
        public var label: String?
        public init(role: String? = nil, label: String? = nil) { self.role = role; self.label = label }
    }

    /// Pro Tools names its main windows after the session, so a saved command would only work in that session.
    public static func generalizeWindow(_ title: String?) -> String? {
        guard let title else { return nil }
        for prefix in ["Edit: ", "Mix: "] where title.hasPrefix(prefix) && title.count > prefix.count { return prefix + "*" }
        return title
    }

    /// The nearest Pro Tools track header around the control, as a `within` pattern such as `Lead Vox - * Track`.
    /// Headers read `<name> - <kind> Track`; a name may itself contain " - ".
    public static func within(_ ancestors: [Ancestor]) -> String? {
        for a in ancestors.reversed() {
            guard let label = a.label?.trimmingCharacters(in: .whitespaces), label.hasSuffix(" Track"),
                  let dash = label.range(of: " - ", options: .backwards) else { continue }
            let kind = label[dash.upperBound...]
            let name = label[..<dash.lowerBound]
            guard !name.isEmpty, !kind.contains("-") else { continue }
            return "\(name) - * Track"
        }
        return nil
    }

    /// The target to save: the window generalized, and scoped to its track when it sits in one.
    public static func refine(_ target: Target, ancestors: [Ancestor]) -> Target {
        var t = target
        t.window = generalizeWindow(t.window)
        if t.within == nil, let w = within(ancestors) {
            t.within = w
            // Inside a header the label is enough; an index path would break as tracks move.
            if t.label != nil || t.role != nil { t.path = nil }
        }
        return t
    }

    public static func step(_ target: Target, action: String = "ui.click") -> Step {
        Step(action: action, ["target": target.toJSON()])
    }

    private static let finders = ["button": "button", "popUpButton": "popUp", "checkBox": "checkBox", "radioButton": "radio",
                                  "textField": "textField", "slider": "slider", "staticText": "text"]

    /// A script line in SonicFlow's script API that clicks the control.
    public static func script(_ target: Target, app: String?) -> String {
        let q = { (s: String) in (try? JSONValue.encodeString(.string(s), pretty: false)) ?? "\"\(s)\"" }
        var base = "app(\(q(app ?? "com.example.App")))"
        if let w = target.window { base += ".window(\(q(w)))" }
        if let role = target.role, let finder = finders[role], let label = target.label,
           target.identifier == nil, target.path == nil, target.index == nil, target.within == nil {
            return "await \(base).\(finder)(\(q(label))).click();"
        }
        var parts: [String] = []
        if let r = target.role { parts.append("role: \(q(r))") }
        if let l = target.label { parts.append("label: \(q(l))") }
        if let w = target.within { parts.append("within: \(q(w))") }
        if let i = target.identifier { parts.append("identifier: \(q(i))") }
        if let p = target.path { parts.append("path: [\(p.map(String.init).joined(separator: ", "))]") }
        if let i = target.index { parts.append("index: \(i)") }
        return "await \(base).element({ \(parts.joined(separator: ", ")) }).click();"
    }
}

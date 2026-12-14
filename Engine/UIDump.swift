import Foundation

/// A control and what's inside it, as `ui.dump` reports it: enough to write a target for it, or to answer what an
/// app shows, without the app at hand.
public struct UIDumpNode: Codable, Hashable, Sendable {
    public var role: String?
    public var subrole: String?
    public var title: String?
    public var label: String?
    public var value: String?
    public var identifier: String?
    public var enabled: Bool?
    public var children: [UIDumpNode]?

    public init(role: String? = nil, subrole: String? = nil, title: String? = nil, label: String? = nil, value: String? = nil,
                identifier: String? = nil, enabled: Bool? = nil, children: [UIDumpNode]? = nil) {
        self.role = role; self.subrole = subrole; self.title = title; self.label = label; self.value = value
        self.identifier = identifier; self.enabled = enabled; self.children = children
    }

    /// How many nodes, this one included.
    public var count: Int { 1 + (children ?? []).reduce(0) { $0 + $1.count } }

    /// One line for this node: role, then title, description and value where they say something.
    public var line: String {
        var parts = [(role ?? "?").replacingOccurrences(of: "AX", with: "") + (subrole.map { " (\($0.replacingOccurrences(of: "AX", with: "")))" } ?? "")]
        if let t = title, !t.isEmpty { parts.append("\"\(t)\"") }
        if let l = label, !l.isEmpty, l != title { parts.append("desc \"\(l)\"") }
        if let v = value, !v.isEmpty, v != title, v != label { parts.append("= \"\(v.count > 80 ? String(v.prefix(80)) + "…" : v)\"") }
        if let i = identifier, !i.isEmpty { parts.append("id \(i)") }
        if enabled == false { parts.append("(disabled)") }
        return parts.joined(separator: " ")
    }

    /// The tree as indented Markdown list lines, up to `maxLines`.
    public func outline(maxLines: Int = 2000) -> [String] {
        var out: [String] = []
        func walk(_ n: UIDumpNode, _ depth: Int) {
            guard out.count < maxLines else { return }
            out.append(String(repeating: "  ", count: depth) + "- " + n.line)
            for c in n.children ?? [] { walk(c, depth + 1) }
        }
        walk(self, 0)
        if count > out.count { out.append("- … \(count - out.count) more not shown") }
        return out
    }

    public var json: JSONValue { (try? JSONBridge.toJSON(self)) ?? .null }

    public init?(json: JSONValue) {
        guard case .object(let o) = json, o["role"] != nil || o["children"] != nil, let n = try? JSONBridge.fromJSON(UIDumpNode.self, json) else { return nil }
        self = n
    }
}

/// A menu item as `menu.list` reports it.
public struct MenuListing: Codable, Hashable, Sendable {
    public var title: String
    public var enabled: Bool
    public var checked: Bool
    public var submenu: Bool

    public init(title: String, enabled: Bool = true, checked: Bool = false, submenu: Bool = false) {
        self.title = title; self.enabled = enabled; self.checked = checked; self.submenu = submenu
    }

    public var line: String {
        "- \(checked ? "✓ " : "")\(title)\(submenu ? " ›" : "")\(enabled ? "" : " (disabled)")"
    }

    public static func list(json: JSONValue) -> [MenuListing]? {
        guard case .array(let a) = json, !a.isEmpty else { return nil }
        let items = a.compactMap { try? JSONBridge.fromJSON(MenuListing.self, $0) }
        return items.count == a.count ? items : nil
    }
}

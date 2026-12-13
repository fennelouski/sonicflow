import Foundation

/// A label an app renamed in an update, such as Pro Tools 2024.10 turning "Plug-in" into "Plugin".
/// Packs ship these in fixes.json so commands keep working on both sides of the change.
public struct LabelFix: Codable, Hashable, Sendable {
    /// Bundle ID of the app that renamed the label.
    public var app: String
    /// Version constraint the new label applies to, such as ">=2024.10". Empty means every version.
    public var versions: String?
    public var from: String
    public var to: String
    public var note: String?

    public init(app: String, versions: String? = nil, from: String, to: String, note: String? = nil) {
        self.app = app; self.versions = versions; self.from = from; self.to = to; self.note = note
    }

    /// True when the fix covers this app version. A fix with a version range needs a known version.
    public func applies(app bundleID: String?, version: String?) -> Bool {
        guard let bundleID, bundleID.caseInsensitiveCompare(app) == .orderedSame else { return false }
        guard let v = versions?.trimmingCharacters(in: .whitespaces), !v.isEmpty else { return true }
        guard let version else { return false }
        return VersionRequirement.satisfies(version, v)
    }

    /// Ellipses written as "…" or "...", case ignored, outer spaces trimmed.
    static func same(_ a: String, _ b: String) -> Bool {
        func n(_ s: String) -> String { s.replacingOccurrences(of: "…", with: "...").trimmingCharacters(in: .whitespaces) }
        return n(a).caseInsensitiveCompare(n(b)) == .orderedSame
    }

    /// Reads a fixes.json file: either a list of fixes or {"fixes": [...]}.
    public static func load(_ url: URL) throws -> [LabelFix] {
        let data = try Data(contentsOf: url)
        if let list = try? JSONDecoder().decode([LabelFix].self, from: data) { return list }
        struct Wrapped: Decodable { var fixes: [LabelFix] }
        return try JSONDecoder().decode(Wrapped.self, from: data).fixes
    }
}

public enum LabelFixer {
    /// Actions whose labels can be renamed by an app update.
    static let actions: Set<String> = ["menu.click", "menu.isEnabled", "menu.isChecked", "window.focus", "window.move",
                                       "window.resize", "window.close", "wait.window"]

    static func covers(_ action: String) -> Bool { action.hasPrefix("ui.") || actions.contains(action) }

    /// Swaps renamed labels in a rendered step. Returns the new step and one note per swap.
    public static func apply(_ fixes: [LabelFix], to step: Step) -> (Step, [String]) {
        guard !fixes.isEmpty, covers(step.action) else { return (step, []) }
        var json = step.json
        var notes: [String] = []

        func fixed(_ s: String) -> String {
            guard let f = fixes.first(where: { LabelFix.same($0.from, s) }) else { return s }
            notes.append("Used \"\(f.to)\" for \"\(f.from)\"" + (f.note.map { " (\($0))" } ?? "") + ".")
            return f.to
        }

        if step.action.hasPrefix("menu.") {
            if let items = json["path"]?.arrayValue {
                json["path"] = .array(items.map { $0.stringValue.map { .string(fixed($0)) } ?? $0 })
            } else if let text = json["path"]?.stringValue {
                let parts = text.components(separatedBy: ">").map { fixed($0.trimmingCharacters(in: .whitespaces)) }
                json["path"] = .array(parts.map { .string($0) })
            }
        }
        if case .object(var t)? = json["target"] {
            for key in ["label", "window"] { if let s = t[key]?.stringValue { t[key] = .string(fixed(s)) } }
            json["target"] = .object(t)
        }
        // A list value is a pop-up path, such as ["plug-in", "EQ", "EQ3 7-Band"]. Plain text values are left alone.
        if step.action == "ui.setValue" || step.action == "ui.select", let items = json["value"]?.arrayValue {
            json["value"] = .array(items.map { $0.stringValue.map { .string(fixed($0)) } ?? $0 })
        }
        if step.action.hasPrefix("window.") || step.action == "wait.window", let s = json["title"]?.stringValue {
            json["title"] = .string(fixed(s))
        }
        return notes.isEmpty ? (step, []) : (Step(json: .object(json)), notes)
    }
}

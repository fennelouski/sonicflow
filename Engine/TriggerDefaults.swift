import Foundation

/// What a new trigger starts with, and the apps offered wherever a trigger or step names an app.
public enum TriggerDefaults {
    /// A new trigger works where its command does: in the command's own app, or everywhere for a command
    /// that names none.
    public static func scope(forCommandApp app: String?) -> TriggerScope {
        guard let app = app?.trimmingCharacters(in: .whitespaces), !app.isEmpty else { return .global }
        return .app(bundleID: app)
    }

    /// Whether choosing a command should move a trigger's Where along with it: only while the person
    /// hasn't chosen one themselves, that is, while it is still everywhere or the last command's app.
    public static func shouldFollow(_ scope: TriggerScope, previousCommandApp: String?) -> Bool {
        switch scope {
        case .global: return true
        case .app(let b): return b == previousCommandApp
        case .window: return false
        }
    }
}

/// The apps an app menu offers, by name: the one already chosen, the person's DAWs, then running apps,
/// each once. The bundle ID stays under Advanced.
public enum AppChoices {
    public struct Choice: Hashable, Sendable {
        public var bundleID: String
        public var name: String
        public init(bundleID: String, name: String) { self.bundleID = bundleID; self.name = name }
    }

    public static func list(current: String?, daws: [String], running: [(bundleID: String, name: String)]) -> [Choice] {
        var out: [Choice] = []
        var seen = Set<String>()
        func add(_ id: String, _ name: String) {
            let id = id.trimmingCharacters(in: .whitespaces)
            guard !id.isEmpty, seen.insert(id.lowercased()).inserted else { return }
            out.append(Choice(bundleID: id, name: name))
        }
        if let current { add(current, AppNames.display(current)) }
        for d in daws { if let id = AppNames.bundleID(forName: d) { add(id, AppNames.display(id)) } }
        for r in running.sorted(by: { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }) { add(r.bundleID, r.name) }
        return out
    }
}

extension KeyboardMap {
    /// "Which key runs Bounce?": keyboard triggers whose command name, shortcut or key matches the words
    /// typed, best first. Turned-off triggers are left out.
    public static func search(_ triggers: [Trigger], for query: String, app: String?, name: (String) -> String?) -> [(chord: KeyChord, trigger: Trigger)] {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return [] }
        let words = q.lowercased().split(separator: " ").map(String.init)
        return hotkeys(triggers, app: app).compactMap { item -> (Int, (chord: KeyChord, trigger: Trigger))? in
            let title = (name(item.trigger.commandID) ?? item.trigger.commandID).lowercased()
            let keys = [item.chord.display.lowercased(), item.chord.description.lowercased(), label(item.chord.key).lowercased()]
            let hay = ([title] + keys).joined(separator: " ")
            guard words.allSatisfy({ hay.contains($0) }) else { return nil }
            let rank = title.hasPrefix(q.lowercased()) ? 0 : title.contains(q.lowercased()) ? 1 : 2
            return (rank, item)
        }
        .sorted { $0.0 != $1.0 ? $0.0 < $1.0 : $0.1.chord.display < $1.1.chord.display }
        .map(\.1)
    }
}

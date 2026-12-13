import Foundation
import Engine

/// Turning a pack's suggested shortcuts on and off. Each becomes an ordinary trigger whose ID names the pack,
/// so it can be changed like any other and the set can be turned off again.
public enum ShortcutSets {
    public struct Suggestion: Hashable, Sendable {
        public var shortcut: SuggestedShortcut
        public var trigger: Trigger?
        /// Why it won't be turned on: the key doesn't parse, or another trigger already uses it there.
        public var problem: String?
        /// A warning that doesn't stop it, such as a DAW shortcut it takes over.
        public var warning: String?
    }

    public static func triggerID(_ pack: PackManifest, _ index: Int) -> String { "\(pack.id).shortcut.\(index)" }

    public static func isFromSet(_ trigger: Trigger, of pack: PackManifest) -> Bool { trigger.id.hasPrefix("\(pack.id).shortcut.") }

    public static func isOn(_ pack: PackManifest, in triggers: [Trigger]) -> Bool { triggers.contains { isFromSet($0, of: pack) } }

    /// Each suggestion with the trigger it would add and anything in the way.
    public static func review(_ pack: PackManifest, against existing: [Trigger]) -> [Suggestion] {
        let others = existing.filter { !isFromSet($0, of: pack) }
        return (pack.shortcuts ?? []).enumerated().map { i, s in
            guard let chord = KeyChord(parsing: s.key) else { return Suggestion(shortcut: s, problem: "\(s.key) isn't a shortcut SonicFlow understands.") }
            let scope: TriggerScope = pack.app.map { app in s.window.map { .window(bundleID: app, titlePattern: $0) } ?? .app(bundleID: app) } ?? .global
            let t = Trigger(id: triggerID(pack, i), input: .hotkey(chord), commandID: s.commandID, scope: scope)
            if others.contains(where: { $0.enabled && $0.input == t.input && $0.scope == t.scope }) {
                return Suggestion(shortcut: s, trigger: t, problem: "You already use \(chord.description) here.")
            }
            let warning = ConflictChecker.conflicts(in: [t]).first?.message
            return Suggestion(shortcut: s, trigger: t, warning: warning)
        }
    }

    /// The trigger list with the pack's set turned on: suggestions without problems are added, replacing an older copy.
    public static func turnOn(_ pack: PackManifest, in existing: [Trigger]) -> [Trigger] {
        let kept = existing.filter { !isFromSet($0, of: pack) }
        return kept + review(pack, against: existing).filter { $0.problem == nil }.compactMap(\.trigger)
    }

    /// The trigger list without the pack's set.
    public static func turnOff(_ pack: PackManifest, in existing: [Trigger]) -> [Trigger] { existing.filter { !isFromSet($0, of: pack) } }
}

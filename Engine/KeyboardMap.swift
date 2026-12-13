import Foundation

/// Which keys your shortcuts use, laid out like a Mac keyboard, for one set of modifier keys at a time.
public enum KeyboardMap {
    /// A US Mac keyboard by row, with the numeric keypad as its own block. Keys use KeyChord names.
    public static let rows: [[String]] = [
        ["escape", "f1", "f2", "f3", "f4", "f5", "f6", "f7", "f8", "f9", "f10", "f11", "f12"],
        ["`", "1", "2", "3", "4", "5", "6", "7", "8", "9", "0", "-", "=", "delete"],
        ["tab", "q", "w", "e", "r", "t", "y", "u", "i", "o", "p", "[", "]", "\\"],
        ["a", "s", "d", "f", "g", "h", "j", "k", "l", ";", "'", "return"],
        ["z", "x", "c", "v", "b", "n", "m", ",", ".", "/"],
        ["space", "left", "down", "up", "right"],
    ]
    public static let keypad: [[String]] = [
        ["clear", "num=", "num/", "num*"],
        ["num7", "num8", "num9", "num-"],
        ["num4", "num5", "num6", "num+"],
        ["num1", "num2", "num3", "enter"],
        ["num0", "num."],
    ]

    /// Other names for the same key, so "period" and "." land on one key.
    static let aliases: [String: String] = [
        "minus": "-", "equal": "=", "backslash": "\\", "comma": ",", "period": ".", "slash": "/", "grave": "`",
        "esc": "escape", "backspace": "delete", "semicolon": ";", "quote": "'",
        "leftbracket": "[", "rightbracket": "]",
    ]

    public static func normalized(_ key: String) -> String { aliases[key.lowercased()] ?? key.lowercased() }

    /// How a key is labelled on the map.
    public static func label(_ key: String) -> String {
        switch key {
        case "escape": return "esc"
        case "delete": return "⌫"
        case "return": return "return"
        case "enter": return "enter"
        case "space": return "space"
        case "left": return "←"
        case "right": return "→"
        case "up": return "↑"
        case "down": return "↓"
        case "clear": return "clear"
        default:
            if key.hasPrefix("num") { return String(key.dropFirst(3)) }
            return key.uppercased()
        }
    }

    /// Keyboard triggers that apply in an app (global, that app's and its windows'), or all of them when
    /// `app` is nil. Turned-off triggers are left out.
    public static func hotkeys(_ triggers: [Trigger], app: String?) -> [(chord: KeyChord, trigger: Trigger)] {
        triggers.compactMap { t in
            guard t.enabled, case .hotkey(let k) = t.input else { return nil }
            if let app {
                switch t.scope {
                case .global: break
                case .app(let b), .window(let b, _): if b != app { return nil }
                }
            }
            return (KeyChord(normalized(k.key), k.modifiers), t)
        }
    }

    /// Triggers on each key for one set of modifiers.
    public static func uses(_ triggers: [Trigger], modifiers: Set<KeyChord.Modifier>, app: String?) -> [String: [Trigger]] {
        var out: [String: [Trigger]] = [:]
        for (k, t) in hotkeys(triggers, app: app) where k.modifiers == modifiers { out[k.key, default: []].append(t) }
        return out
    }

    /// The modifier sets your shortcuts use, most used first (then fewer keys first), so the map can offer them as tabs.
    public static func modifierSets(_ triggers: [Trigger], app: String?) -> [Set<KeyChord.Modifier>] {
        let counts = Dictionary(grouping: hotkeys(triggers, app: app), by: { $0.chord.modifiers }).mapValues(\.count)
        return counts.sorted {
            if $0.value != $1.value { return $0.value > $1.value }
            if $0.key.count != $1.key.count { return $0.key.count < $1.key.count }
            return name($0.key) < name($1.key)
        }.map(\.key)
    }

    public static func name(_ mods: Set<KeyChord.Modifier>) -> String {
        mods.isEmpty ? "No modifier" : mods.sorted().map(\.symbol).joined(separator: " ")
    }

    /// Keys a trigger uses that aren't on the map, such as F13 or Home, so they can be listed under it.
    public static func offMap(_ triggers: [Trigger], app: String?) -> [(chord: KeyChord, trigger: Trigger)] {
        let onMap = Set((rows + keypad).flatMap { $0 })
        return hotkeys(triggers, app: app).filter { !onMap.contains($0.chord.key) }
    }

    /// The pack a trigger came from, when it's part of a pack's shortcut set (IDs like "pack-id.shortcut.3").
    public static func pack(of trigger: Trigger) -> String? {
        guard let r = trigger.id.range(of: ".shortcut.") else { return nil }
        return String(trigger.id[..<r.lowerBound])
    }

    /// How the triggers on one key get along.
    public enum KeyStatus: Equatable, Sendable {
        case free, single
        /// Two triggers with the same scope: only one can run.
        case clash
        /// A more specific trigger (an app's or a window's) takes over from a wider one there.
        case overrides
        /// Different apps use the key; each works in its own app.
        case perApp
    }

    public static func status(_ triggers: [Trigger]) -> KeyStatus {
        if triggers.isEmpty { return .free }
        if triggers.count == 1 { return .single }
        let scopes = triggers.map(\.scope)
        if Set(scopes).count < scopes.count { return .clash }
        func app(_ s: TriggerScope) -> String? {
            switch s { case .global: return nil; case .app(let b), .window(let b, _): return b }
        }
        // A global one under an app's, or an app's under one of its windows', is an override.
        for a in scopes {
            for b in scopes where a != b {
                if a.specificity < b.specificity && (app(a) == nil || app(a) == app(b)) { return .overrides }
            }
        }
        return .perApp
    }
}

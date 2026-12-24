import Foundation

/// Reads the key commands Logic Pro saves in its settings. Logic keeps your keys when you update it, so a key that's
/// Apple's default in the new version can still be another command's on a Mac that has had Logic for years.
public enum LogicKeys {
    /// The key a Logic command has, as a shortcut. `table` is KeyCommands in Logic's settings:
    /// a number for each command, with its key. Nil when nothing is saved, so the default key is the best guess.
    /// Throws when keys are saved and this command has none.
    public static func chord(_ id: String, in table: [String: Any]?) throws -> KeyChord? {
        guard let table, !table.isEmpty else { return nil }
        guard let entry = table[id] as? [String: Any], let chord = chord(entry) else {
            throw AutomationError.actionFailed("Logic has no key for this command. Give it one in Logic Pro > Key Commands > Edit Assignments (Option-K).")
        }
        return chord
    }

    static func chord(_ entry: [String: Any]) -> KeyChord? {
        guard let code = (entry["CharCode"] as? NSNumber)?.intValue, let mods = (entry["Modifier"] as? NSNumber)?.intValue,
              let scalar = UnicodeScalar(code), code > 0 else { return nil }
        let named = [13: "return", 9: "tab", 32: "space", 127: "delete", 63232: "up", 63233: "down", 63234: "left", 63235: "right", 63272: "forwarddelete"]
        guard let key = named[code] ?? ((33...126).contains(code) ? String(Character(scalar)).lowercased() : nil) else { return nil }
        let held = [(4, "ctrl"), (32, "opt"), (1, "shift"), (8, "cmd")].filter { mods & $0.0 != 0 }.map(\.1)
        return KeyChord(parsing: (held + [key]).joined(separator: "+"))
    }
}

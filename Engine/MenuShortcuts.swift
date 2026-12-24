import Foundation

/// A menu item that shows a keyboard shortcut, as an app's own menus list it.
public struct MenuShortcut: Codable, Hashable, Sendable {
    public var path: [String]
    /// As steps write it: "cmd+shift+n".
    public var key: String
    public var enabled: Bool

    public init(path: [String], key: String, enabled: Bool = true) { self.path = path; self.key = key; self.enabled = enabled }

    public var title: String { path.joined(separator: " > ") }

    public static func list(json: JSONValue) -> [MenuShortcut]? {
        guard case .array(let a) = json, !a.isEmpty else { return nil }
        let items = a.compactMap { try? JSONBridge.fromJSON(MenuShortcut.self, $0) }
        return items.count == a.count ? items : nil
    }
}

/// What the shortcuts in an app's menus say about the keys commands press. A key press can't be tried without
/// doing something, but an app's menus show which item a shortcut belongs to.
public enum MenuShortcuts {
    // MARK: Reading a menu item

    /// The shortcut macOS reports for a menu item. `character` is the item's key as text, `glyph` its picture for a
    /// key that has none, such as an arrow, and `keyName` the key's name when the item gives a key code.
    /// In `modifiers`, Command is on unless bit 8 is set. Bit 16, the Globe key, isn't in Apple's headers.
    public static func chord(character: String?, glyph: Int?, keyName: String?, modifiers: Int) -> KeyChord? {
        var mods = Set<KeyChord.Modifier>()
        if modifiers & 1 != 0 { mods.insert(.shift) }
        if modifiers & 2 != 0 { mods.insert(.opt) }
        if modifiers & 4 != 0 { mods.insert(.ctrl) }
        if modifiers & 8 == 0 { mods.insert(.cmd) }
        if modifiers & 16 != 0 { mods.insert(.fn) }
        // A keypad key shows the same character as the one above the letters, so its key code decides.
        if let k = keyName, k.hasPrefix("num") || k == "clear" || k == "enter" { return KeyChord(k, mods) }
        if let c = character?.unicodeScalars.first {
            if let named = special[c.value] { return KeyChord(named, mods) }
            if c.value > 32, c.value < 0xF700 || c.value > 0xF8FF, let text = character { return KeyChord(text, mods) }
        }
        if let g = glyph, let named = glyphs[g] { return KeyChord(named, mods) }
        return keyName.map { KeyChord($0, mods) }
    }

    /// Control characters, AppKit's function key characters, and the symbols menus draw for keys: Force Quit reports ⎋.
    static let special: [UInt32: String] = {
        var t: [UInt32: String] = [0x03: "enter", 0x08: "delete", 0x09: "tab", 0x0A: "return", 0x0D: "return", 0x19: "tab", 0x1B: "escape", 0x20: "space",
                                   0x7F: "delete", 0xF700: "up", 0xF701: "down", 0xF702: "left", 0xF703: "right", 0xF728: "forwarddelete",
                                   0xF729: "home", 0xF72B: "end", 0xF72C: "pageup", 0xF72D: "pagedown", 0xF739: "clear", 0xF746: "help",
                                   0x238B: "escape", 0x232B: "delete", 0x2326: "forwarddelete", 0x23CE: "return", 0x21A9: "return", 0x2305: "enter", 0x2324: "enter",
                                   0x21E5: "tab", 0x21E4: "tab", 0x2423: "space", 0x2327: "clear", 0x2190: "left", 0x2191: "up", 0x2192: "right", 0x2193: "down",
                                   0x2196: "home", 0x2198: "end", 0x21DE: "pageup", 0x21DF: "pagedown"]
        for n in 1...20 { t[0xF703 + UInt32(n)] = "f\(n)" }
        return t
    }()

    /// The Menu Manager's glyph numbers (Carbon's Menus.h).
    static let glyphs: [Int: String] = {
        var t = [0x02: "tab", 0x03: "tab", 0x04: "enter", 0x09: "space", 0x0A: "forwarddelete", 0x0B: "return", 0x0C: "return", 0x0D: "return",
                 0x17: "delete", 0x1B: "escape", 0x1C: "clear", 0x62: "pageup", 0x64: "left", 0x65: "right", 0x66: "home", 0x67: "help",
                 0x68: "up", 0x69: "end", 0x6A: "down", 0x6B: "pagedown", 0x87: "f13", 0x88: "f14", 0x89: "f15"]
        for n in 1...12 { t[0x6E + n] = "f\(n)" }
        for n in 16...19 { t[0x8F + n - 16] = "f\(n)" }
        return t
    }()

    // MARK: Comparing

    static let aliases = ["minus": "-", "equal": "=", "backslash": "\\", "comma": ",", "period": ".", "slash": "/", "grave": "`", "esc": "escape", "backspace": "delete"]
    /// Symbols a US keyboard types with Shift. A menu can show "+" where a step presses shift+=.
    static let shifted: [String: String] = ["+": "=", "_": "-", "{": "[", "}": "]", "|": "\\", ":": ";", "\"": "'", "<": ",", ">": ".", "?": "/", "~": "`",
                                            "!": "1", "@": "2", "#": "3", "$": "4", "%": "5", "^": "6", "&": "7", "*": "8", "(": "9", ")": "0"]

    /// One spelling for chords that press the same keys.
    static func normal(_ c: KeyChord) -> KeyChord {
        if let base = shifted[c.key] { return KeyChord(base, c.modifiers.union([.shift])) }
        let key = aliases[c.key] ?? c.key
        // Laptops need Fn to reach F1 or Home, so there it says how the key is typed. With a letter it's another shortcut:
        // Fn-Ctrl-F is macOS's Fill, whatever the app does with Ctrl-F.
        let reachedWithFn = special.values.contains(key)
        return KeyChord(key, reachedWithFn ? c.modifiers.subtracting([.fn]) : c.modifiers)
    }

    /// The menu items a shortcut belongs to. Several can share one, such as items that are only on in some windows.
    public static func items(for chord: KeyChord, in menus: [MenuShortcut]) -> [MenuShortcut] {
        let wanted = normal(chord)
        return menus.filter { m in parse(m.key).map(normal) == wanted }
    }

    /// `KeyChord(parsing:)` splits at "+", so a key that is a plus is read here.
    static func parse(_ key: String) -> KeyChord? {
        guard key.hasSuffix("+"), !key.hasSuffix("num+") else { return KeyChord(parsing: key) }
        return KeyChord("+", KeyChord.modifiers(parsing: String(key.dropLast())))
    }

    /// What a dry run says about a shortcut it didn't press. Nil when the app's menus couldn't be read.
    public static func note(for chord: KeyChord, app: String, menus: [MenuShortcut]?) -> String? {
        guard let menus, !menus.isEmpty else { return nil }
        let hits = items(for: chord, in: menus)
        guard !hits.isEmpty else { return "\(chord.display) isn't in \(app)'s menus, so only pressing it shows what it does." }
        return "In \(app)'s menus, \(chord.display) is " + hits.prefix(3).map(\.title).joined(separator: ", or ") + "."
    }

    // MARK: Checking commands

    /// The menu item a key step chooses when the app has it, instead of pressing its shortcut.
    public static func menu(of step: Step) -> [String] {
        step["menu"]?.arrayValue?.compactMap(\.stringValue)
            ?? step["menu"]?.stringValue?.components(separatedBy: ">").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty } ?? []
    }

    /// Every shortcut a command presses, with the app it goes to. A shortcut that is filled in as it runs is left out,
    /// and so is one that only stands in for a menu item.
    public static func pressed(by c: Command) -> [(chord: KeyChord, app: String?)] {
        var out: [(KeyChord, String?)] = []
        func add(_ text: String, _ app: String?) {
            guard !text.contains("{{"), let k = KeyChord(parsing: text), k.isPressable, !out.contains(where: { $0.0 == k && $0.1 == app }) else { return }
            out.append((k, app))
        }
        func walk(_ steps: [Step]) {
            for s in steps where !s.disabled {
                if s.action == "keys.press", menu(of: s).isEmpty, let k = s["key"]?.stringValue ?? s["keys"]?.stringValue { add(k, s["app"]?.stringValue ?? c.app) }
                for key in Step.nestedKeys { walk(s.nested(key)) }
            }
        }
        switch c.kind {
        case .macro: walk(c.steps)
        case .script(let source):
            let pattern = try! NSRegularExpression(pattern: #"keys\.press\(\s*["']([^"']+)["']"#)
            for m in pattern.matches(in: source, range: NSRange(source.startIndex..., in: source)) {
                if let r = Range(m.range(at: 1), in: source) { add(String(source[r]), c.app) }
            }
        }
        return out
    }

    /// A table to read beside the app: each command's shortcuts and the menu items they belong to.
    public static func markdown(_ commands: [Command], app: String, menus: [MenuShortcut]) -> String {
        let family = Set(AppFamily.members(app))
        var rows: [String] = [], unlisted: [String] = []
        for c in commands.sorted(by: { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }) {
            for (chord, target) in pressed(by: c) where target.map({ $0 == app || family.contains($0) }) ?? false {
                let hits = items(for: chord, in: menus)
                if hits.isEmpty { unlisted.append("- \(c.name) (`\(c.id)`): \(chord)") } else {
                    rows.append("| \(c.name) | `\(chord)` | \(hits.map(\.title).joined(separator: "<br>")) |")
                }
            }
        }
        var lines = ["# Shortcuts in \(AppNames.display(app))'s menus", "",
                     "\(rows.count) of \(rows.count + unlisted.count) shortcuts are in the menus. Check that each item does what its command says."]
        if !rows.isEmpty { lines += ["", "| Command | Shortcut | Menu item |", "| --- | --- | --- |"] + rows }
        if !unlisted.isEmpty { lines += ["", "## Not in the menus", "", "Only pressing these shows what they do.", ""] + unlisted }
        return lines.joined(separator: "\n") + "\n"
    }
}

import Foundation

// MARK: Decks

/// A grid of buttons with sub-decks, shown on a Stream Deck or on screen.
public struct Deck: Codable, Identifiable, Hashable, Sendable {
    public var schemaVersion: Int = 1
    public var id: String
    public var name: String
    public var rows: Int
    public var columns: Int
    /// Bundle ID this deck belongs to. Used to switch decks with the frontmost app.
    public var app: String?
    /// With `app`: only when the focused window's title matches, such as `Mix: *`. Takes `*` and `?` wildcards.
    public var window: String?
    /// With `app`: the deck to show when the app comes forward, if it has several without a window.
    public var isAppDefault: Bool?
    public var buttons: [DeckButton]
    /// Set on sub-decks: the deck that opens this one. A Back key is added on hardware (see `backPosition`).
    public var parentID: String?
    /// Knobs on a Stream Deck +, left to right. Missing in older files.
    public var dials: [DeckDial]?
    /// Fills the deck's free keys from a list in live state, such as track or marker names, one key per item.
    public var list: DeckList?
    /// False keeps the deck, and the decks it opens, off phones and tablets. Missing means shown.
    public var showOnPhones: Bool?

    /// The decks phones get: all but those set not to show on phones, and the sub-decks under those.
    public static func forPhones(_ decks: [Deck]) -> [Deck] {
        var hidden = Set(decks.filter { $0.showOnPhones == false }.map(\.id))
        var grew = true
        while grew {
            grew = false
            for d in decks where !hidden.contains(d.id) {
                if let parent = d.parentID, hidden.contains(parent) { hidden.insert(d.id); grew = true }
            }
        }
        return decks.filter { !hidden.contains($0.id) }
    }

    public init(id: String = IDGenerator.make(), name: String, rows: Int = 3, columns: Int = 5, app: String? = nil,
                buttons: [DeckButton] = [], parentID: String? = nil) {
        self.id = id; self.name = name; self.rows = rows; self.columns = columns; self.app = app; self.buttons = buttons; self.parentID = parentID
    }

    public var capacity: Int { rows * columns }

    /// The deck to show for the frontmost app and window: a top-level deck for that app whose window pattern
    /// matches, else one for that app with no window pattern. Nil when no deck belongs to the app.
    /// With `windowOnly`, only a deck whose window pattern matches, so a dialog opening doesn't change the deck.
    public static func forContext(_ decks: [Deck], bundleID: String?, windowTitle: String?, windowOnly: Bool = false) -> Deck? {
        guard let bundleID else { return nil }
        let mine = decks.filter { $0.app == bundleID && $0.parentID == nil }.sorted { $0.name < $1.name }
        if let title = windowTitle, let d = mine.first(where: { d in d.window.map { !$0.isEmpty && Wildcard.matches($0, title) } ?? false }) {
            return d
        }
        if windowOnly { return nil }
        let plain = mine.filter { ($0.window ?? "").isEmpty }
        return plain.first { $0.isAppDefault == true } ?? plain.first
    }

    public func dial(_ index: Int) -> DeckDial? { dials?.first { $0.index == index } }

    public mutating func set(_ dial: DeckDial) {
        var list = dials ?? []
        list.removeAll { $0.index == dial.index }
        list.append(dial)
        dials = list.sorted { $0.index < $1.index }
    }

    public func button(at position: Int) -> DeckButton? { buttons.first { $0.position == position } }

    /// Decks in list order, each under its parent at any depth, with how deep it is. A deck whose parent is missing,
    /// or in a loop of parents, is listed at the top level, so every deck shows once.
    public static func outline(_ decks: [Deck]) -> [(deck: Deck, depth: Int)] {
        let ids = Set(decks.map(\.id))
        var children: [String: [Deck]] = [:]
        for d in decks { if let p = d.parentID, ids.contains(p), p != d.id { children[p, default: []].append(d) } }
        var out: [(deck: Deck, depth: Int)] = [], seen = Set<String>()
        func visit(_ d: Deck, _ depth: Int) {
            guard seen.insert(d.id).inserted else { return }
            out.append((d, depth))
            for c in children[d.id] ?? [] { visit(c, depth + 1) }
        }
        for d in decks where d.parentID == nil || !ids.contains(d.parentID!) || d.parentID == d.id { visit(d, 0) }
        for d in decks where !seen.contains(d.id) { visit(d, 0) }  // parents in a loop
        return out
    }

    /// On a sub-deck, the key that goes back to the parent: a key you labelled "Back", else the first free key,
    /// else the last key. Nil on a top-level deck.
    public var backPosition: Int? {
        guard parentID != nil, capacity > 0 else { return nil }
        if let own = buttons.first(where: { $0.label.trimmingCharacters(in: .whitespaces).caseInsensitiveCompare("Back") == .orderedSame
                                            && $0.commandID == nil && $0.subDeckID == nil && $0.position < capacity }) { return own.position }
        return firstFreePosition ?? capacity - 1
    }

    /// What a hardware key shows: the deck's own button, or the Back key on a sub-deck.
    /// The deck position a hardware key shows, keeping rows and columns where they are: key 5 on a 5-wide
    /// Stream Deck is row 2, column 1 of the deck, whatever the deck's width. Nil for a key past the deck's edge.
    public func position(forKey key: Int, deviceColumns: Int) -> Int? {
        guard deviceColumns > 0, key >= 0 else { return nil }
        let row = key / deviceColumns, column = key % deviceColumns
        guard row < rows, column < columns else { return nil }
        return row * columns + column
    }

    /// What a device of this size leaves off, for the deck designer, or nil when the deck fits.
    public func fitNote(deviceName: String, rows deviceRows: Int, columns deviceColumns: Int) -> String? {
        let hiddenKeys = buttons.filter { b in
            let row = b.position / max(columns, 1), column = b.position % max(columns, 1)
            return row >= deviceRows || column >= deviceColumns
        }
        guard !hiddenKeys.isEmpty else { return nil }
        let names = hiddenKeys.sorted { $0.position < $1.position }.map(\.label).filter { !$0.isEmpty }
        let shown = names.prefix(3).joined(separator: ", ") + (names.count > 3 ? " and \(names.count - 3) more" : "")
        return "\(deviceName) has \(deviceRows) × \(deviceColumns) keys, so \(hiddenKeys.count == 1 ? "1 key doesn't" : "\(hiddenKeys.count) keys don't") show" + (shown.isEmpty ? "." : ": \(shown).")
    }

    public func hardwareButton(at position: Int) -> DeckButton? {
        if position == backPosition, button(at: position)?.label.caseInsensitiveCompare("Back") != .orderedSame {
            return DeckButton(id: "back", position: position, label: "Back", icon: "sf:chevron.left", color: "#33373D", textColor: "#F2F3F4")
        }
        return button(at: position)
    }

    /// The first key, row by row, that has no command, sub-deck or label: where Add to deck puts a command.
    public var firstFreePosition: Int? {
        (0..<capacity).first { pos in
            guard let b = button(at: pos) else { return true }
            return b.commandID == nil && b.subDeckID == nil && b.label.trimmingCharacters(in: .whitespaces).isEmpty
        }
    }

    public mutating func set(_ button: DeckButton) {
        buttons.removeAll { $0.position == button.position }
        buttons.append(button)
        buttons.sort { $0.position < $1.position }
    }

    /// Puts a command on a key, as when one is dragged onto it. The key keeps its look but takes the command's
    /// name, and lights while the command runs. A key that opened a sub-deck now runs the command instead.
    public mutating func assign(commandID: String, label: String, at position: Int) {
        guard position >= 0, position < capacity else { return }
        var b = button(at: position) ?? DeckButton(position: position, label: label)
        b.commandID = commandID
        b.subDeckID = nil
        b.label = label
        b.stateRules.removeAll { $0.key.hasPrefix("command.") && $0.key.hasSuffix(".running") }
        b.stateRules.append(StateRule(key: "command.\(commandID).running", equals: .bool(true), color: StateRule.runningColor, textColor: StateRule.runningTextColor))
        set(b)
    }

    /// Grid sizes of supported hardware, so a deck can be laid out to match.
    public static let presets: [(name: String, rows: Int, columns: Int)] = [
        ("Stream Deck Mini", 2, 3), ("Stream Deck", 3, 5), ("Stream Deck +", 2, 4), ("Stream Deck XL", 4, 8),
        ("Phone", 4, 3), ("Tablet", 4, 6),
    ]
}

public struct DeckButton: Codable, Identifiable, Hashable, Sendable {
    public var id: String
    /// Zero-based index into the grid, row by row.
    public var position: Int
    public var label: String
    public var commandID: String?
    /// Opens a sub-deck instead of running a command.
    public var subDeckID: String?
    /// Built-in icon name, SF Symbol ("sf:mic"), emoji, or a path to a PNG/SVG in the library.
    public var icon: String?
    /// Hex color such as #22252A.
    public var color: String?
    public var textColor: String?
    /// The color its text is drawn in: its own, or else dark or light, whichever reads better on its color.
    /// Nil on a key without a color, which each surface draws in its theme.
    public var ink: String? { textColor ?? color.flatMap { Self.ink(on: $0) } }
    public static func ink(on hex: String) -> String? {
        guard let v = Int(hex.hasPrefix("#") ? String(hex.dropFirst()) : hex, radix: 16), hex.count >= 6 else { return nil }
        let c = [v >> 16 & 255, v >> 8 & 255, v & 255].map { x -> Double in
            let s = Double(x) / 255
            return s <= 0.03928 ? s / 12.92 : pow((s + 0.055) / 1.055, 2.4)
        }
        // Mid tones keep light text, as most keys have; dark text starts where light falls below 3 to 1.
        return 0.2126 * c[0] + 0.7152 * c[1] + 0.0722 * c[2] > 0.27 ? "#141517" : "#F2F3F4"
    }
    /// Rules that change the look from live app state, such as "red while record is armed".
    public var stateRules: [StateRule]
    /// On a key a list deck made: the inputs its command gets, from the list item (see `DeckList`). Not saved by hand.
    public var inputs: [String: JSONValue]?
    /// On the More key of a list deck: pages the list on by this many pages, wrapping round.
    public var pageStep: Int?

    public init(id: String = IDGenerator.make(), position: Int, label: String, commandID: String? = nil, subDeckID: String? = nil,
                icon: String? = nil, color: String? = nil, textColor: String? = nil, stateRules: [StateRule] = []) {
        self.id = id; self.position = position; self.label = label; self.commandID = commandID; self.subDeckID = subDeckID
        self.icon = icon; self.color = color; self.textColor = textColor; self.stateRules = stateRules
    }

    /// The look of a key whose command just failed, so the failure shows on the Stream Deck you're looking at.
    public static let failedColor = "#4A1F1F"
    public static let failedTextColor = "#FF8A80"

    /// Applies the first rule that matches the current state. A key whose command just failed shows red over any rule.
    /// Live values in the label, such as `Take {{take.number}}`, are filled in, as on a designed surface.
    public func resolved(with state: [String: JSONValue]) -> DeckButton {
        var b = resolvedIgnoringFailure(with: state)
        b.label = SurfaceItem.liveText(b.label, state: state)
        if let id = commandID?.split(separator: "#").first, state["command.\(id).failed"]?.boolValue == true {
            b.color = Self.failedColor
            b.textColor = Self.failedTextColor
        }
        return b
    }

    /// The key as its state rules draw it, without the red of a recent failure.
    public func resolvedIgnoringFailure(with state: [String: JSONValue]) -> DeckButton {
        var b = self
        for rule in stateRules where rule.matches(state) {
            let look = rule.look
            if let c = look.color { b.color = c }
            if let t = look.textColor { b.textColor = t }
            if let l = rule.label { b.label = l }
            if let i = rule.icon { b.icon = i }
            break
        }
        return b
    }
}

extension DeckButton {
    /// Hand-written decks can leave out stateRules (and other optional fields).
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(id: try c.decodeIfPresent(String.self, forKey: .id) ?? IDGenerator.make(),
                  position: try c.decode(Int.self, forKey: .position),
                  label: try c.decodeIfPresent(String.self, forKey: .label) ?? "",
                  commandID: try c.decodeIfPresent(String.self, forKey: .commandID),
                  subDeckID: try c.decodeIfPresent(String.self, forKey: .subDeckID),
                  icon: try c.decodeIfPresent(String.self, forKey: .icon),
                  color: try c.decodeIfPresent(String.self, forKey: .color),
                  textColor: try c.decodeIfPresent(String.self, forKey: .textColor),
                  stateRules: try c.decodeIfPresent([StateRule].self, forKey: .stateRules) ?? [])
        inputs = try c.decodeIfPresent([String: JSONValue].self, forKey: .inputs)
        pageStep = try c.decodeIfPresent(Int.self, forKey: .pageStep)
    }
}

public struct StateRule: Codable, Hashable, Sendable {
    /// A state key, such as "protools.recordArmed" or "command.<id>.running".
    public var key: String
    public var equals: JSONValue
    public var color: String?
    public var textColor: String?
    public var label: String?
    public var icon: String?

    public init(key: String, equals: JSONValue = true, color: String? = nil, textColor: String? = nil, label: String? = nil, icon: String? = nil) {
        self.key = key; self.equals = equals; self.color = color; self.textColor = textColor; self.label = label; self.icon = icon
    }

    /// Amber is for what's happening now, as everywhere in the app; green is for on and done.
    public static let runningColor = "#3B2D14", runningTextColor = "#F2A93B"

    /// The rule's colors. Decks and packs made before amber gave a running command the green of something that's on.
    var look: (color: String?, textColor: String?) {
        let isOld = key.hasPrefix("command.") && key.hasSuffix(".running") && color == "#1F3B35"
        return isOld ? (Self.runningColor, textColor == "#4FD1B5" ? Self.runningTextColor : textColor) : (color, textColor)
    }

    public func matches(_ state: [String: JSONValue]) -> Bool {
        let v = state[key] ?? .null
        if equals == v { return true }
        if let a = equals.boolValue, let b = v.boolValue, case .bool = equals { return a == b }
        return false
    }

    /// A key that shows something on or off, such as Loop playback, in one step: the look while `key` is true and,
    /// when it differs from the key's own, the look while it's false. Before the state is known the key's own look shows.
    public struct OnOff: Hashable, Sendable {
        public var key: String
        public var on: StateRule
        public var off: StateRule?
        public init(key: String, on: StateRule, off: StateRule? = nil) { self.key = key; self.on = on; self.off = off }

        /// Green while on, as the starter packs' lit keys are.
        public static func standard(_ key: String, onLabel: String? = nil) -> OnOff {
            OnOff(key: key, on: StateRule(key: key, equals: true, color: "#1F3B35", textColor: "#4FD1B5", label: onLabel))
        }

        /// The rules to save: the on rule, then the off rule if it changes anything.
        public var rules: [StateRule] {
            var on = self.on; on.key = key; on.equals = true
            guard var off, off.color != nil || off.textColor != nil || off.label != nil || off.icon != nil else { return [on] }
            off.key = key; off.equals = false
            return [on, off]
        }

        /// The on/off pair these rules are, or nil when they're anything else: one key, true then optionally false.
        public init?(rules: [StateRule]) {
            guard let first = rules.first, first.equals == .bool(true), rules.count <= 2 else { return nil }
            if rules.count == 2 { guard rules[1].key == first.key, rules[1].equals == .bool(false) else { return nil } }
            self.init(key: first.key, on: first, off: rules.count == 2 ? rules[1] : nil)
        }
    }
}

// MARK: Triggers

/// Triggers live per Mac and never sync, since hardware differs by room.
public struct Trigger: Codable, Identifiable, Hashable, Sendable {
    public var id: String
    public var input: TriggerInput
    public var commandID: String
    public var scope: TriggerScope
    public var enabled: Bool
    /// For an endless encoder: the command for turns to the left. Without one, every turn runs `commandID`
    /// and {{dialDelta}} says which way.
    public var leftCommandID: String?
    /// For a single-key shortcut (a letter, a digit, Space, an arrow): true to fire even while a text
    /// field has focus. Left out, the key types as usual there (see `TypingGuard`).
    public var firesWhileTyping: Bool?

    public init(id: String = IDGenerator.make(), input: TriggerInput, commandID: String, scope: TriggerScope = .global, enabled: Bool = true,
                leftCommandID: String? = nil, firesWhileTyping: Bool? = nil) {
        self.id = id; self.input = input; self.commandID = commandID; self.scope = scope; self.enabled = enabled
        self.leftCommandID = leftCommandID; self.firesWhileTyping = firesWhileTyping
    }
}

public enum TriggerInput: Codable, Hashable, Sendable {
    case hotkey(KeyChord)
    case midi(MIDIInput)
    case osc(address: String)
    case streamDeck(deckID: String, position: Int)
    case surface(deckID: String, position: Int)
    /// An app launches, quits, comes forward, or opens or closes a window.
    case appEvent(AppEventInput)
    /// A file lands in a folder and stops growing, such as a finished bounce.
    case fileAdded(FileArrivalInput)
    /// A time of day, on chosen weekdays or once on a date.
    case schedule(Schedule)
    /// This Mac wakes, or a Stream Deck, MIDI device or phone connects or disconnects.
    case system(SystemEventInput)
    /// A key on a USB keypad such as an X-keys, or a foot pedal.
    case keypad(KeypadInput)

    public var kindName: String {
        switch self {
        case .hotkey: return "Keyboard"
        case .midi: return "MIDI"
        case .osc: return "OSC"
        case .streamDeck: return "Stream Deck"
        case .surface: return "Surface"
        case .appEvent: return "App"
        case .fileAdded: return "File"
        case .schedule: return "Schedule"
        case .system(let e): return e.kind.isDevice ? "Device" : "Mac"
        case .keypad: return "Keypad"
        }
    }

    /// Events fire every trigger that matches them, wherever the user is. Inputs fire one, by scope.
    public var isEvent: Bool {
        switch self { case .appEvent, .fileAdded, .schedule, .system: return true; default: return false }
    }

    public var displayName: String {
        switch self {
        case .hotkey(let k): return k.display
        case .midi(let m): return m.display
        case .osc(let a): return a
        case .streamDeck(let d, let p): return "Deck \(d) key \(p + 1)"
        case .surface(let d, let p): return "Surface \(d) button \(p + 1)"
        case .appEvent(let e): return e.display
        case .fileAdded(let f): return f.display
        case .schedule(let s): return s.display
        case .system(let e): return e.display
        case .keypad(let k): return k.display
        }
    }
}

/// A key on a USB keypad. Keys are numbered as the keypad numbers them: column × 8 + row, from 0, or 0 to 2 for a
/// foot pedal's left, middle and right pedal.
public struct KeypadInput: Codable, Hashable, Sendable {
    /// The keypad's model, such as "X-keys XK-24"; nil for a key on any keypad.
    public var device: String?
    public var key: Int

    public init(device: String? = nil, key: Int) { self.device = device; self.key = key }

    public var isPedal: Bool { device?.hasSuffix("foot pedal") == true }

    public var display: String {
        let name = Self.keyName(key, pedal: isPedal)
        return "\(device ?? "Keypad"), \(name.prefix(1).lowercased() + name.dropFirst())"
    }

    static let pedals = ["Left pedal", "Middle pedal", "Right pedal"]

    public static func keyName(_ index: Int, pedal: Bool) -> String {
        if pedal { return pedals.indices.contains(index) ? pedals[index] : "Pedal \(index + 1)" }
        return "Column \(index / 8 + 1), row \(index % 8 + 1)"
    }
}

public struct MIDIInput: Codable, Hashable, Sendable {
    public enum Kind: String, Codable, Sendable { case note, cc, programChange }
    /// How the input runs its command.
    public enum Mode: String, Codable, CaseIterable, Sendable {
        /// On a note-on or a CC above zero, like a button. The default.
        case press
        /// On a note-off or a CC back to zero, so holding a pad can mean something.
        case release
        /// On every value, passing {{midiValue}} (0 to 127) and {{midiValue01}} (0 to 1). For faders and knobs.
        case value
        /// An endless encoder: passes {{dialSteps}} and {{dialDelta}} like a Stream Deck dial.
        case relative

        public var display: String {
            switch self { case .press: return "Press"; case .release: return "Release"; case .value: return "Value"; case .relative: return "Endless encoder" }
        }
    }
    /// How an endless encoder sends turns. Controllers call these "relative 1/2/3" or similar.
    public enum Encoding: String, Codable, CaseIterable, Sendable {
        /// 1, 2, 3… right; 127, 126, 125… left. The most common.
        case twosComplement
        /// 65, 66… right; 63, 62… left (64 means no change). Also called binary offset or "3FH/41H".
        case offset64
        /// 1, 2… right; 65, 66… left.
        case signBit

        public var display: String {
            switch self { case .twosComplement: return "1 / 127"; case .offset64: return "65 / 63"; case .signBit: return "1 / 65" }
        }
    }

    public var kind: Kind
    /// 1–16, or nil for any channel.
    public var channel: Int?
    public var number: Int
    /// Source name. Nil matches any controller.
    public var source: String?
    /// Nil is press, so older files read the same.
    public var mode: Mode?
    /// For endless encoders. Nil is two's complement.
    public var encoding: Encoding?

    public init(kind: Kind, channel: Int? = nil, number: Int, source: String? = nil, mode: Mode? = nil, encoding: Encoding? = nil) {
        self.kind = kind; self.channel = channel; self.number = number; self.source = source
        self.mode = mode == .press ? nil : mode; self.encoding = encoding
    }

    public var effectiveMode: Mode { mode ?? .press }

    /// What a control probably is, from the values a CC sent in the second after Learn caught it:
    /// a button (one value and zero), an endless encoder (small steps around 0 or 64, repeated) or a fader or
    /// knob (many different values). Nil when there's too little to tell, which keeps Press.
    public static func guessMode(values: [Int]) -> (mode: Mode, encoding: Encoding?)? {
        guard values.count >= 3 else { return nil }
        let distinct = Set(values)
        if distinct.subtracting([0]).count <= 1 { return (.press, nil) }
        let repeated = distinct.count < values.count
        let twosRight = 1...15, twosLeft = 113...127, offset = 57...71, signLeft = 65...79
        if repeated && !distinct.contains(0) && !distinct.contains(64) {
            if distinct.allSatisfy({ twosRight.contains($0) || twosLeft.contains($0) }) && distinct.contains(where: { twosLeft.contains($0) || $0 <= 3 }) {
                return (.relative, .twosComplement)
            }
            if distinct.allSatisfy({ offset.contains($0) }) { return (.relative, .offset64) }
            if distinct.allSatisfy({ twosRight.contains($0) || signLeft.contains($0) }) { return (.relative, .signBit) }
        }
        return distinct.count >= 4 ? (.value, nil) : nil
    }

    /// Signed detents from one encoder message: negative is left. Zero means no turn.
    public static func decode(_ value: Int, _ encoding: Encoding) -> Int {
        let v = max(0, min(127, value))
        switch encoding {
        case .twosComplement: return v == 0 || v == 64 ? 0 : (v < 64 ? v : v - 128)
        case .offset64: return v - 64
        case .signBit: return v == 0 || v == 64 ? 0 : (v < 64 ? v : -(v - 64))
        }
    }

    public var display: String {
        let ch = channel.map { " ch \($0)" } ?? ""
        let suffix = effectiveMode == .press ? "" : " (\(effectiveMode.display.lowercased()))"
        switch kind {
        case .note: return "Note \(number)\(ch)\(suffix)"
        case .cc: return "CC \(number)\(ch)\(suffix)"
        case .programChange: return "Program \(number)\(ch)"
        }
    }
}

public enum TriggerScope: Codable, Hashable, Sendable {
    case global
    case app(bundleID: String)
    /// A window title pattern within an app. `*` matches any run of characters.
    case window(bundleID: String, titlePattern: String)

    /// Higher is more specific. The most specific scope wins when two triggers share an input.
    public var specificity: Int {
        switch self { case .global: return 0; case .app: return 1; case .window: return 2 }
    }

    public func matches(bundleID: String?, windowTitle: String?) -> Bool {
        switch self {
        case .global: return true
        case .app(let b): return b == bundleID
        case .window(let b, let pattern):
            guard b == bundleID, let t = windowTitle else { return false }
            return Wildcard.matches(pattern, t)
        }
    }

    public var displayName: String {
        switch self {
        case .global: return "All apps"
        case .app(let b): return AppNames.display(b)
        case .window(let b, let p): return "\(AppNames.display(b)), \(p)"
        }
    }
}

public enum Wildcard {
    /// Case-insensitive glob match supporting `*` and `?`.
    public static func matches(_ pattern: String, _ text: String) -> Bool {
        let p = Array(pattern.lowercased()), t = Array(text.lowercased())
        var pi = 0, ti = 0, star = -1, mark = 0
        while ti < t.count {
            if pi < p.count, p[pi] == "?" || p[pi] == t[ti] { pi += 1; ti += 1 }
            else if pi < p.count, p[pi] == "*" { star = pi; mark = ti; pi += 1 }
            else if star >= 0 { pi = star + 1; mark += 1; ti = mark }
            else { return false }
        }
        while pi < p.count, p[pi] == "*" { pi += 1 }
        return pi == p.count
    }
}

/// A keyboard shortcut. Stored as text like "ctrl+shift+n" so files stay readable.
public struct KeyChord: Codable, Hashable, Sendable, CustomStringConvertible {
    public enum Modifier: String, Codable, CaseIterable, Sendable, Comparable {
        case ctrl, opt, shift, cmd, fn
        public static func < (a: Modifier, b: Modifier) -> Bool { allCases.firstIndex(of: a)! < allCases.firstIndex(of: b)! }
        public var symbol: String {
            switch self { case .ctrl: return "Ctrl"; case .opt: return "Opt"; case .shift: return "Shift"; case .cmd: return "Cmd"; case .fn: return "Fn" }
        }
    }

    public var modifiers: Set<Modifier>
    /// Lowercase key name: "n", "5", "f5", "return", "space", "left".
    public var key: String

    public init(_ key: String, _ modifiers: Set<Modifier> = []) {
        self.key = key.lowercased(); self.modifiers = modifiers
    }

    /// Parses "cmd+shift+n", "Ctrl N" or "⌘⇧N".
    /// Modifier keys named in text such as "shift+cmd" or "⌘⇧". Other words are ignored.
    public static func modifiers(parsing text: String) -> Set<Modifier> {
        KeyChord(parsing: text + "+a")?.modifiers ?? []
    }

    /// Every key name a step can press: the names Actions/Mac/Input.swift's `keyCodes` table has codes for.
    /// Kept here so lint can check keys on any machine; change both together.
    public static let keyNames: Set<String> = [
        "a", "b", "c", "d", "e", "f", "g", "h", "i", "j", "k", "l", "m", "n", "o", "p", "q", "r", "s", "t", "u", "v", "w", "x", "y", "z", "0", "1", "2", "3", "4", "5", "6", "7", "8", "9", "-", "minus", "=", "equal", "[", "]", "\\", "backslash", ";", "'", ",", "comma", ".", "period", "/", "slash", "`", "grave", "return", "enter", "tab", "space", "delete", "backspace", "forwarddelete", "escape", "esc", "left", "right", "up", "down", "home", "end", "pageup", "pagedown", "help", "f1", "f2", "f3", "f4", "f5", "f6", "f7", "f8", "f9", "f10", "f11", "f12", "f13", "f14", "f15", "f16", "f17", "f18", "f19", "f20", "num0", "num1", "num2", "num3", "num4", "num5", "num6", "num7", "num8", "num9", "num.", "num+", "num-", "num*", "num/", "num=", "clear",
    ]

    /// Whether SonicFlow has a key code for this chord's key, so a step can press it.
    public var isPressable: Bool { Self.keyNames.contains(key) }

    public init?(parsing text: String) {
        var mods = Set<Modifier>()
        var s = text
        let symbols: [(String, Modifier)] = [("⌘", .cmd), ("⌥", .opt), ("⇧", .shift), ("⌃", .ctrl)]
        for (sym, m) in symbols where s.contains(sym) { mods.insert(m); s = s.replacingOccurrences(of: sym, with: "+") }
        var key: String?
        // The keypad's plus key, "num+", ends in the separator, so it's taken off before splitting.
        if s.lowercased().hasSuffix("num+") { key = "num+"; s = String(s.dropLast(4)) }
        let parts = s.split(whereSeparator: { $0 == "+" || $0 == " " }).map { $0.lowercased() }
        for p in parts where !p.isEmpty {
            switch p {
            case "cmd", "command", "meta": mods.insert(.cmd)
            case "ctrl", "control": mods.insert(.ctrl)
            case "opt", "option", "alt": mods.insert(.opt)
            case "shift": mods.insert(.shift)
            case "fn": mods.insert(.fn)
            default:
                if key == "num+" { return nil }
                key = p
            }
        }
        guard let k = key else { return nil }
        self.init(k, mods)
    }

    public var description: String {
        (modifiers.sorted().map(\.rawValue) + [key]).joined(separator: "+")
    }
    /// Display form used in the design: "Ctrl N".
    public var display: String {
        (modifiers.sorted().map(\.symbol) + [key.count == 1 ? key.uppercased() : key.capitalized]).joined(separator: " ")
    }

    public init(from decoder: Decoder) throws {
        let s = try decoder.singleValueContainer().decode(String.self)
        guard let k = KeyChord(parsing: s) else { throw FormatError.invalid("Can't read shortcut \(s)") }
        self = k
    }
    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(description)
    }
}

// MARK: Surfaces

/// A phone or tablet page. V1 surfaces show decks; the free-layout designer is V2.
public struct Surface: Codable, Identifiable, Hashable, Sendable {
    public var schemaVersion: Int = 1
    public var id: String
    public var name: String
    /// Decks shown as tabs when the surface has no free layout.
    public var deckIDs: [String]
    public var showTransport: Bool
    public var showMixer: Bool
    /// The screen the layout is drawn for. Phones scale it to fit, so a phone layout also works on a bigger phone.
    public var device: SurfaceDevice
    /// Buttons, faders, labels and groups, placed freely in points of the device's screen. See SurfaceLayout.swift.
    public var items: [SurfaceItem]
    /// The app this surface is for, by bundle ID, such as a pack's DAW. Setup offers it for that app's phones.
    public var app: String?
    /// Named sets of values, such as Insert A to Insert E, chosen on the phone. The chosen one's values go to every
    /// command the surface runs, as inputs, and fill `{{name}}` in its labels, so one layout serves several tracks.
    public var presets: [SurfacePreset]

    public init(id: String = IDGenerator.make(), name: String, deckIDs: [String] = [], showTransport: Bool = true, showMixer: Bool = true,
                device: SurfaceDevice = .phone, items: [SurfaceItem] = [], app: String? = nil, presets: [SurfacePreset] = []) {
        self.id = id; self.name = name; self.deckIDs = deckIDs; self.showTransport = showTransport; self.showMixer = showMixer
        self.device = device; self.items = items; self.app = app; self.presets = presets
    }

    enum CodingKeys: String, CodingKey { case schemaVersion, id, name, deckIDs, showTransport, showMixer, device, items, app, presets }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(schemaVersion, forKey: .schemaVersion); try c.encode(id, forKey: .id); try c.encode(name, forKey: .name)
        try c.encode(deckIDs, forKey: .deckIDs); try c.encode(showTransport, forKey: .showTransport); try c.encode(showMixer, forKey: .showMixer)
        try c.encode(device, forKey: .device); try c.encode(items, forKey: .items); try c.encodeIfPresent(app, forKey: .app)
        if !presets.isEmpty { try c.encode(presets, forKey: .presets) }
    }

    /// The state key holding the name of the preset chosen on phones. Every phone shows the same one.
    public var presetStateKey: String { "surface.\(id).preset" }

    /// The chosen preset: the one named in state, else the first. Nil when the surface has none.
    public func chosenPreset(state: [String: JSONValue]) -> SurfacePreset? {
        if case .string(let name)? = state[presetStateKey], let p = presets.first(where: { $0.name == name }) { return p }
        return presets.first
    }

    /// Inputs for a command this surface runs: the chosen preset's values, under what the item itself passes.
    public func inputs(_ own: [String: JSONValue], state: [String: JSONValue]) -> [String: JSONValue] {
        (chosenPreset(state: state)?.values ?? [:]).merging(own) { _, mine in mine }
    }

    /// State for drawing labels: the chosen preset's values first, so `{{slot}}` reads "A", then live state.
    public func labelState(_ state: [String: JSONValue]) -> [String: JSONValue] {
        (chosenPreset(state: state)?.values ?? [:]).merging(state) { preset, _ in preset }
    }

    /// Lenient, so a hand-written surface file needs only an id and a name.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try c.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? 1
        id = try c.decode(String.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        deckIDs = try c.decodeIfPresent([String].self, forKey: .deckIDs) ?? []
        showTransport = try c.decodeIfPresent(Bool.self, forKey: .showTransport) ?? true
        showMixer = try c.decodeIfPresent(Bool.self, forKey: .showMixer) ?? true
        device = try c.decodeIfPresent(SurfaceDevice.self, forKey: .device) ?? .phone
        items = try c.decodeIfPresent([SurfaceItem].self, forKey: .items) ?? []
        app = try c.decodeIfPresent(String.self, forKey: .app)
        presets = try c.decodeIfPresent([SurfacePreset].self, forKey: .presets) ?? []
    }
}

/// One of a surface's presets: a name for its button on the phone, and the values it gives.
public struct SurfacePreset: Codable, Hashable, Sendable {
    public var name: String
    public var values: [String: JSONValue]
    public init(name: String, values: [String: JSONValue]) { self.name = name; self.values = values }
}

// MARK: Packs

/// A folder of commands, decks and icons for one app. `pack.json` sits at its root.
public struct PackManifest: Codable, Identifiable, Hashable, Sendable {
    public var schemaVersion: Int = 1
    public var id: String
    public var name: String
    public var app: String?
    public var version: String
    public var author: String?
    public var description: String?
    /// Every permission the pack's commands use: shell, appleScript, network.
    public var permissions: [String]
    /// Keyboard shortcuts the pack suggests. Off until turned on from Triggers.
    public var shortcuts: [SuggestedShortcut]?
    /// Short lowercase words for finding the pack, such as "mixing" or "post".
    public var tags: [String]?
    /// What changed in each version, newest first. Shown before someone updates.
    public var changes: [Change]?
    /// App state the pack's keys can show, such as Loop Playback being on, read from ticked menu items.
    public var stateWatches: [StateWatch]?
    /// State an app reports over OSC, such as AbletonOSC's replies, set as state keys.
    public var oscFeedback: OSCFeedback?

    public struct Change: Codable, Hashable, Sendable {
        public var version: String
        /// ISO date, such as 2026-12-13.
        public var date: String?
        public var notes: [String]
        public init(version: String, date: String? = nil, notes: [String]) { self.version = version; self.date = date; self.notes = notes }
    }

    public init(id: String, name: String, app: String? = nil, version: String = "1.0.0", author: String? = nil,
                description: String? = nil, permissions: [String] = []) {
        self.id = id; self.name = name; self.app = app; self.version = version; self.author = author
        self.description = description; self.permissions = permissions
    }
}

/// A shortcut a pack suggests for one of its commands, in the pack's app, or in its windows named `window`.
public struct SuggestedShortcut: Codable, Hashable, Sendable {
    public var key: String
    public var commandID: String
    public var window: String?
    public init(key: String, commandID: String, window: String? = nil) { self.key = key; self.commandID = commandID; self.window = window }
}

// MARK: Brand kits

/// A studio's identity: theme, logos, default decks, pack list and a lock list. A folder called a brand kit.
public struct BrandKit: Codable, Hashable, Sendable {
    public var schemaVersion: Int = 1
    public var displayName: String
    /// Relative path inside the kit folder.
    public var logo: String?
    public var welcomeText: String?
    public var supportContact: String?
    public var themeID: String?
    public var lockTheme: Bool
    public var installDecksOnFirstRun: Bool
    public var defaultDecks: [String]
    public var defaultPacks: [String]
    /// Setting keys an admin has locked, such as "appearance.theme" or "triggers.team".
    public var locks: [String]
    public var hideCommunityIndex: Bool
    /// Friendly local address for surfaces, such as control.local.
    public var surfaceHost: String?

    public init(displayName: String, logo: String? = nil, welcomeText: String? = nil, supportContact: String? = nil,
                themeID: String? = nil, lockTheme: Bool = false, installDecksOnFirstRun: Bool = true, defaultDecks: [String] = [],
                defaultPacks: [String] = [], locks: [String] = [], hideCommunityIndex: Bool = false, surfaceHost: String? = nil) {
        self.displayName = displayName; self.logo = logo; self.welcomeText = welcomeText; self.supportContact = supportContact
        self.themeID = themeID; self.lockTheme = lockTheme; self.installDecksOnFirstRun = installDecksOnFirstRun
        self.defaultDecks = defaultDecks; self.defaultPacks = defaultPacks; self.locks = locks
        self.hideCommunityIndex = hideCommunityIndex; self.surfaceHost = surfaceHost
    }

    public func isLocked(_ key: String) -> Bool { locks.contains(key) || (key == "appearance.theme" && lockTheme) }
}

// MARK: Room profiles

/// Devices, paths and defaults for one room, so a freelancer picks the room and gets the right setup.
public struct RoomProfile: Codable, Identifiable, Hashable, Sendable {
    public var id: String
    public var name: String
    public var devices: [String]
    /// Per-Mac variables, such as {"bounceFolder": "/Volumes/Mixes"}. Resolve as {{bounceFolder}}.
    public var variables: [String: String]
    public var deckForDevice: [String: String]

    public init(id: String = IDGenerator.make(), name: String, devices: [String] = [], variables: [String: String] = [:], deckForDevice: [String: String] = [:]) {
        self.id = id; self.name = name; self.devices = devices; self.variables = variables; self.deckForDevice = deckForDevice
    }
}

/// Breadth-first search of a tree of controls, nearest first. With `inside`, only nodes below one that
/// `inside` accepts are matched, so a target can be scoped to one container, such as a track's header.
public enum TreeSearch {
    public static func all<N>(from root: N, children: (N) -> [N], matches: (N) -> Bool, inside: ((N) -> Bool)? = nil,
                              includeRoot: Bool = true, maxNodes: Int = 8000, limit: Int = 500) -> [N] {
        var queue: [(N, Bool)] = includeRoot ? [(root, inside == nil)] : children(root).map { ($0, inside == nil) }
        var head = 0
        var out: [N] = []
        // Each control can take an app several milliseconds to describe, and Logic's Browser has thousands. A step that was
        // stopped, or has timed out, shouldn't keep the run waiting for the rest.
        while head < queue.count, head < maxNodes, out.count < limit, !Task.isCancelled {
            let (n, isInside) = queue[head]; head += 1
            if isInside, matches(n) { out.append(n) }
            let childInside = isInside || (inside?(n) ?? false)
            queue += children(n).map { ($0, childInside) }
        }
        return out
    }

    /// Follows a target's `inside`: each step's `index`th match within the one before. Nil when a step isn't there.
    /// A step is looked for below its container, so a group inside a group of the same name is found.
    public static func descend<N>(from root: N, steps: [Target], children: (N) -> [N], matches: (Target, N) -> Bool,
                                  within: (Target) -> ((N) -> Bool)? = { _ in nil }) -> N? {
        var node = root
        for step in steps {
            guard let next = below(node, step, children: children, matches: matches, within: within).dropFirst(step.index ?? 0).first else { return nil }
            node = next
        }
        return node
    }

    /// What's below a container and fits, up to the target's own `index`, or up to `limit` without one.
    public static func below<N>(_ node: N, _ target: Target, children: (N) -> [N], matches: (Target, N) -> Bool,
                                within: (Target) -> ((N) -> Bool)? = { _ in nil }, maxNodes: Int = 8000, limit: Int = 500) -> [N] {
        let wanted = target.index.map { $0 + 1 } ?? limit
        if target.direct == true { return Array(children(node).filter { matches(target, $0) }.prefix(wanted)) }
        return all(from: node, children: children, matches: { matches(target, $0) }, inside: within(target), includeRoot: false,
                   maxNodes: maxNodes, limit: wanted)
    }
}

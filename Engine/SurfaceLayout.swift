import Foundation

// MARK: Surface designer model
//
// A surface is a page for a phone or tablet. With no items it shows its decks as tabs, as before.
// With items it shows a free layout: buttons, faders, labels and groups placed in points of the
// device's screen, on an 8-point grid. Phones scale the layout to fit their own screen.

/// The screen sizes the designer offers. Sizes are CSS points of the usable area, without the system bars.
public enum SurfaceDevice: String, Codable, CaseIterable, Sendable {
    case phone, phoneLandscape, tablet, tabletLandscape

    public var size: (width: Int, height: Int) {
        switch self {
        case .phone: return (392, 720)
        case .phoneLandscape: return (800, 360)
        case .tablet: return (816, 1104)
        case .tabletLandscape: return (1176, 760)
        }
    }

    public var display: String {
        switch self {
        case .phone: return "Phone"
        case .phoneLandscape: return "Phone, landscape"
        case .tablet: return "Tablet"
        case .tabletLandscape: return "Tablet, landscape"
        }
    }
}

public struct SurfaceItem: Codable, Identifiable, Hashable, Sendable {
    public enum Kind: String, Codable, CaseIterable, Sendable {
        /// Runs a command when pressed. Takes state rules, like a deck key.
        case button
        /// Runs a command as it moves, with {{surfaceValue}} from 0 to 1 and {{surfaceValue127}} from 0 to 127.
        case fader
        /// Text only.
        case label
        /// A titled frame. Moving a group moves what's inside it.
        case group
        /// Two values from one finger, across and up, with {{surfaceX}} and {{surfaceY}} from 0 to 1 and
        /// {{surfaceX127}} and {{surfaceY127}} from 0 to 127. For pan and width, or a filter's cutoff and resonance.
        case xyPad
        /// A picture: an image file in the library, or an SF Symbol. Drawn behind buttons and faders, so it can
        /// be a logo, a diagram of the booth or a background.
        case image
        /// A box to type in and a Go key. The command gets what was typed as {{surfaceText}}: a bar number, a
        /// timecode, a marker or track name.
        case textField
        /// Rows from a list in live state, such as the session's markers or tracks, that scroll. Tapping a row runs
        /// the list's command with that row as its inputs, as a list deck's key does, and the selected row is lit.
        case list

        public var display: String {
            switch self {
            case .xyPad: return "XY pad"
            case .textField: return "Text field"
            default: return rawValue.capitalized
            }
        }
        /// The size a new item starts at.
        public var defaultSize: (width: Int, height: Int) {
            switch self {
            case .button: return (88, 88)
            case .fader: return (72, 256)
            case .label: return (176, 40)
            case .group: return (296, 208)
            case .image: return (120, 120)
            case .xyPad: return (200, 200)
            case .textField: return (240, 56)
            case .list: return (296, 280)
            }
        }
        /// The smallest size the designer allows. Buttons and faders keep a 44-point touch target.
        public var minimumSize: (width: Int, height: Int) {
            switch self {
            case .button: return (48, 48)
            case .fader: return (48, 96)
            case .label: return (48, 24)
            case .group: return (96, 64)
            case .image: return (24, 24)
            case .xyPad: return (96, 96)
            case .textField: return (120, 44)
            case .list: return (120, 96)
            }
        }
        public var runsCommand: Bool { self == .button || self == .fader || self == .xyPad || self == .textField || self == .list }
    }

    public var id: String
    public var kind: Kind
    public var x: Int
    public var y: Int
    public var width: Int
    public var height: Int
    public var label: String
    public var commandID: String?
    public var icon: String?
    public var color: String?
    public var textColor: String?
    /// Buttons and labels: looks that follow live state, as on deck keys.
    public var stateRules: [StateRule]?
    /// Buttons only: a deck or surface the phone shows when pressed, in place of running a command.
    /// A deck ID, or "surface:" and a surface ID.
    public var opens: String?
    /// Faders only: how the value under the fader reads. Percent when left out.
    public var valueFormat: ValueFormat?
    /// Faders only: springs back to the middle when let go and passes how far it moved, like an endless
    /// encoder, in place of a position. For nudging, scrolling and jog.
    public var relative: Bool?
    /// Faders only: what a touch does. Jump, when left out, moves the fader to the finger; drag leaves it
    /// where it is and moves it by as much as the finger moves, so touching it never makes the level jump.
    public var touch: Touch?
    /// Relative faders only: how many `{{surfaceSteps}}` the whole travel is worth, for commands that press a
    /// key once per step, such as nudge or scroll. 24 when left out.
    public var stepsPerTravel: Int?
    /// Faders only: a command to run once when the finger lifts, with the final `{{surfaceValue}}`, or for a
    /// relative fader `{{surfaceDelta}}`, how far the whole drag moved. For a write-once step after a move.
    public var releaseCommandID: String?
    /// Faders only: the state key that holds the fader's position, in place of `surface.<surface>.<item>`.
    /// A script or another command that sets it moves the fader on every phone.
    public var valueKey: String?
    /// Text fields only: which keyboard the phone shows. Text when left out.
    public var keyboard: Keyboard?
    /// Lists only: where the rows come from and what a tap runs, as for a list deck. `commandID` is not used.
    public var list: DeckList?

    public enum Keyboard: String, Codable, CaseIterable, Sendable {
        /// Letters, for names.
        case text
        /// Digits, for a bar or track number.
        case number
        /// Digits and colons, for a timecode such as 00:01:30:00.
        case timecode

        public var display: String { rawValue.capitalized }
    }

    /// The longest text a text field passes on; the rest is dropped.
    public static let maxTextLength = 200

    public enum Touch: String, Codable, CaseIterable, Sendable {
        case jump, drag
    }

    /// How a fader shows its value. Only what's shown changes: the command still gets 0 to 1 and 0 to 127.
    public enum ValueFormat: String, Codable, CaseIterable, Sendable {
        case percent, midi, decibels, pan

        public var display: String {
            switch self {
            case .percent: return "Percent"
            case .midi: return "0 to 127"
            case .decibels: return "Decibels"
            case .pan: return "Pan, L to R"
            }
        }

        /// The fader's value as text. Decibels follow a common fader taper: 0 dB at three quarters, +6 dB at the top.
        public func text(_ value: Double) -> String {
            let v = min(1, max(0, value))
            switch self {
            case .percent: return "\(Int((v * 100).rounded()))%"
            case .midi: return "\(Int((v * 127).rounded()))"
            case .decibels:
                let db = 48 * log10(v / 0.75)
                if v <= 0 || db < -90 { return "−∞ dB" }
                let r = (db * 10).rounded() / 10
                return r == 0 ? "0.0 dB" : (r > 0 ? "+" : "−") + String(format: "%.1f dB", abs(r))
            case .pan:
                let c = Int(((v - 0.5) * 200).rounded())
                return c == 0 ? "C" : (c < 0 ? "L\(-c)" : "R\(c)")
            }
        }
    }

    public init(id: String = IDGenerator.make(), kind: Kind, x: Int = 0, y: Int = 0, width: Int? = nil, height: Int? = nil,
                label: String = "", commandID: String? = nil, icon: String? = nil, color: String? = nil, textColor: String? = nil,
                stateRules: [StateRule]? = nil, opens: String? = nil, valueFormat: ValueFormat? = nil, relative: Bool? = nil, touch: Touch? = nil,
                releaseCommandID: String? = nil, valueKey: String? = nil) {
        self.id = id; self.kind = kind; self.x = x; self.y = y
        self.width = width ?? kind.defaultSize.width; self.height = height ?? kind.defaultSize.height
        self.label = label; self.commandID = commandID; self.icon = icon; self.color = color; self.textColor = textColor; self.stateRules = stateRules
        self.opens = opens; self.valueFormat = valueFormat; self.relative = relative; self.touch = touch
        self.releaseCommandID = releaseCommandID; self.valueKey = valueKey
    }

    public var maxX: Int { x + width }
    public var maxY: Int { y + height }
    public var isVertical: Bool { height >= width }

    public func contains(_ other: SurfaceItem) -> Bool {
        other.id != id && other.x >= x && other.y >= y && other.maxX <= maxX && other.maxY <= maxY
    }

    public func overlaps(_ other: SurfaceItem) -> Bool {
        other.id != id && x < other.maxX && other.x < maxX && y < other.maxY && other.y < maxY
    }

    /// Text with live state in it: `{{protools.loop}}` or `{{take ?? 1}}` becomes the state key's value, so a label
    /// can read "Take 4". State keys are flat ("protools.loop" is one key), unlike run variables.
    public static func liveText(_ text: String, state: [String: JSONValue]) -> String {
        guard text.contains("{{") else { return text }
        var out = "", rest = Substring(text)
        while let open = rest.range(of: "{{") {
            out += rest[..<open.lowerBound]
            guard let close = rest[open.upperBound...].range(of: "}}") else { return out + rest[open.lowerBound...] }
            let inner = rest[open.upperBound..<close.lowerBound].trimmingCharacters(in: .whitespaces)
            let parts = inner.components(separatedBy: "??")
            let key = parts[0].trimmingCharacters(in: .whitespaces)
            let value: JSONValue? = state[key] ?? (parts.count > 1 ? Template.lookup("x ?? " + parts[1...].joined(separator: "??"), [:]) : nil)
            switch value {
            case .bool(let b)?: out += b ? "on" : "off"
            case .number(let n)?: out += n.rounded() == n && abs(n) < 1e15 ? String(Int(n)) : String(format: "%.2f", n)
            case let v?: out += v.stringValue ?? v.description
            case nil: out += "–"
            }
            rest = rest[close.upperBound...]
        }
        return out + rest
    }

    /// A button drawn as a deck key, so state rules and the failed look work the same way on both.
    public var asDeckButton: DeckButton {
        DeckButton(id: id, position: 0, label: label, commandID: commandID, icon: icon, color: color, textColor: textColor, stateRules: stateRules ?? [])
    }

    /// The state key that remembers a fader's position, so every phone shows the same value.
    public static func faderStateKey(surfaceID: String, itemID: String) -> String { "surface.\(surfaceID).\(itemID)" }

    /// The state key that holds this fader's position: its own `valueKey`, or `surface.<surface>.<item>`.
    public func valueStateKey(surfaceID: String) -> String {
        if let k = valueKey?.trimmingCharacters(in: .whitespaces), !k.isEmpty { return k }
        return Self.faderStateKey(surfaceID: surfaceID, itemID: id)
    }

    /// What a relative fader hands its command: how far it moved since the last run, from -1 (the whole travel
    /// down or left) to 1, and the same in whole steps of 1/127. `carry` keeps the part of a step left over, so
    /// a slow drag made of many tiny moves adds up to the same steps as one quick one.
    public static func relativeInputs(_ delta: Double, carry: inout Double) -> [String: JSONValue] {
        let d = min(1, max(-1, delta))
        let total = d * 127 + carry
        let steps = total.rounded(.towardZero)
        carry = total - steps
        return ["surfaceDelta": .number((d * 1000).rounded() / 1000), "surfaceDelta127": .number(steps)]
    }

    /// Steps a relative fader's whole travel is worth when the item doesn't say.
    public static let defaultStepsPerTravel = 24

    /// The same, plus `{{surfaceSteps}}`: whole steps where the whole travel is `stepsPerTravel`, for a command
    /// that presses a key once per step (repeat a step `{{surfaceSteps}}` times). `stepCarry` keeps its part step.
    public static func relativeInputs(_ delta: Double, carry: inout Double, stepsPerTravel: Int, stepCarry: inout Double) -> [String: JSONValue] {
        var out = relativeInputs(delta, carry: &carry)
        let n = Double(min(1000, max(1, stepsPerTravel)))
        let total = min(1, max(-1, delta)) * n + stepCarry
        let steps = total.rounded(.towardZero)
        stepCarry = total - steps
        out["surfaceSteps"] = .number(steps)
        return out
    }

    /// The state keys that remember an XY pad's point, so every phone shows the same one.
    public static func xyStateKeys(surfaceID: String, itemID: String) -> (x: String, y: String) {
        let base = faderStateKey(surfaceID: surfaceID, itemID: itemID)
        return (base + ".x", base + ".y")
    }

    /// What an XY pad hands its command. Y is 0 at the bottom, as on a fader.
    public static func xyInputs(x: Double, y: Double) -> [String: JSONValue] {
        let x = min(1, max(0, x)), y = min(1, max(0, y))
        return ["surfaceX": .number((x * 1000).rounded() / 1000), "surfaceY": .number((y * 1000).rounded() / 1000),
                "surfaceX127": .number((x * 127).rounded()), "surfaceY127": .number((y * 127).rounded())]
    }

    /// What a fader hands its command.
    public static func faderInputs(_ value: Double) -> [String: JSONValue] {
        let v = min(1, max(0, value))
        return ["surfaceValue": .number((v * 1000).rounded() / 1000), "surfaceValue127": .number((v * 127).rounded())]
    }
}

extension Surface {
    public static let grid = 8

    public var size: (width: Int, height: Int) { device.size }
    public var hasLayout: Bool { !items.isEmpty }

    public func item(_ id: String) -> SurfaceItem? { items.first { $0.id == id } }

    static func snap(_ v: Int) -> Int { Int((Double(v) / Double(grid)).rounded()) * grid }

    /// Adds an item of this kind at the first free spot, scanning rows from the top left, and returns its id.
    @discardableResult
    public mutating func add(_ kind: SurfaceItem.Kind, label: String? = nil, commandID: String? = nil) -> String {
        var item = SurfaceItem(kind: kind, label: label ?? (kind == .label ? "Label" : kind == .group ? "Group" : ""), commandID: commandID)
        let (w, h) = size
        let step = Self.grid * 2
        var placed = false
        // A new key may sit inside a group; a new group must not cover anything.
        let blocking = items.filter { kind == .group || $0.kind != .group }
        search: for y in stride(from: Self.grid * 2, through: max(Self.grid * 2, h - item.height), by: step) {
            for x in stride(from: Self.grid * 2, through: max(Self.grid * 2, w - item.width), by: step) {
                item.x = x; item.y = y
                if !blocking.contains(where: { $0.overlaps(item) }) {
                    placed = true; break search
                }
            }
        }
        if !placed { item.x = Self.grid * 2; item.y = Self.grid * 2 }
        items.append(item)
        return item.id
    }

    /// Moves an item to a point, snapped to the grid and kept on screen. A group brings what's inside it.
    public mutating func move(_ id: String, x: Int, y: Int) {
        guard let i = items.firstIndex(where: { $0.id == id }) else { return }
        let old = items[i]
        let (w, h) = size
        let nx = min(max(0, Self.snap(x)), max(0, w - old.width))
        let ny = min(max(0, Self.snap(y)), max(0, h - old.height))
        let dx = nx - old.x, dy = ny - old.y
        let inside = old.kind == .group ? Set(items.filter { old.contains($0) }.map(\.id)) : []
        for j in items.indices where items[j].id == id || inside.contains(items[j].id) {
            items[j].x += dx; items[j].y += dy
        }
    }

    /// Resizes an item from its top left corner, snapped, no smaller than its kind allows and kept on screen.
    public mutating func resize(_ id: String, width: Int, height: Int) {
        guard let i = items.firstIndex(where: { $0.id == id }) else { return }
        let it = items[i]
        let (w, h) = size
        let minSize = it.kind.minimumSize
        items[i].width = min(max(minSize.width, Self.snap(width)), w - it.x)
        items[i].height = min(max(minSize.height, Self.snap(height)), h - it.y)
    }

    public mutating func remove(_ id: String) { items.removeAll { $0.id == id } }

    /// A copy of an item, placed just below and right of it.
    @discardableResult
    public mutating func duplicate(_ id: String) -> String? {
        guard var copy = item(id) else { return nil }
        copy.id = IDGenerator.make()
        items.append(copy)
        move(copy.id, x: copy.x + Self.grid * 2, y: copy.y + Self.grid * 2)
        return copy.id
    }

    /// Moves an item to the front or the back. Groups are drawn behind everything else anyway.
    public mutating func bringToFront(_ id: String) {
        guard let i = items.firstIndex(where: { $0.id == id }) else { return }
        items.append(items.remove(at: i))
    }

    /// Changes the screen size and scales the layout to it, so nothing ends up off screen.
    public mutating func changeDevice(to new: SurfaceDevice) {
        guard new != device else { return }
        let (ow, oh) = device.size, (nw, nh) = new.size
        let sx = Double(nw) / Double(ow), sy = Double(nh) / Double(oh)
        device = new
        for i in items.indices {
            let it = items[i], m = it.kind.minimumSize
            items[i].x = Self.snap(Int(Double(it.x) * sx))
            items[i].y = Self.snap(Int(Double(it.y) * sy))
            items[i].width = max(m.width, Self.snap(Int(Double(it.width) * sx)))
            items[i].height = max(m.height, Self.snap(Int(Double(it.height) * sy)))
            items[i].width = min(items[i].width, nw); items[i].height = min(items[i].height, nh)
            items[i].x = min(items[i].x, nw - items[i].width); items[i].y = min(items[i].y, nh - items[i].height)
        }
    }

    /// Items in drawing order: groups behind, then the rest in file order.
    public var drawOrder: [SurfaceItem] {
        items.filter { $0.kind == .group } + items.filter { $0.kind == .image } + items.filter { $0.kind != .group && $0.kind != .image }
    }

    /// A layout made from a deck: its keys as buttons in the same grid, with a title label above.
    public static func fromDeck(_ deck: Deck, device: SurfaceDevice = .phone) -> Surface {
        var s = Surface(name: deck.name, deckIDs: [deck.id], device: device)
        let (w, h) = device.size
        let g = grid * 2
        let cols = max(1, deck.columns), rows = max(1, deck.rows)
        let top = g + 40 + grid
        let cell = min((w - g * 2 + grid) / cols, (h - top - g + grid) / rows)
        let keySize = max(48, (cell - grid) / grid * grid)
        s.items.append(SurfaceItem(kind: .label, x: g, y: g, width: w - g * 2, height: 40, label: deck.name))
        for b in deck.buttons where b.subDeckID == nil {
            let r = b.position / cols, c = b.position % cols
            guard r < rows else { continue }
            s.items.append(SurfaceItem(kind: .button, x: g + c * (keySize + grid), y: top + r * (keySize + grid), width: keySize, height: keySize,
                                       label: b.label, commandID: b.commandID, icon: b.icon, color: b.color, textColor: b.textColor,
                                       stateRules: b.stateRules.isEmpty ? nil : b.stateRules))
        }
        return s
    }

    /// Problems the designer shows and lint reports. `commandExists` says whether a command ID is in the library,
    /// and `opensExists` whether a deck ID, or "surface:" and an ID, is.
    public func problems(commandExists: (String) -> Bool, opensExists: (String) -> Bool = { _ in true }) -> [String] {
        var out: [String] = []
        let (w, h) = size
        var seen = Set<String>()
        for it in items {
            let name = it.label.isEmpty ? "A \(it.kind.rawValue)" : "\"\(it.label)\""
            if !seen.insert(it.id).inserted { out.append("\(name) has the same id as another item (\(it.id)).") }
            if it.x < 0 || it.y < 0 || it.maxX > w || it.maxY > h { out.append("\(name) is partly off the \(device.display.lowercased()) screen.") }
            if it.kind == .image, (it.icon ?? "").isEmpty { out.append("\(name == "A image" ? "An image" : name) has no picture yet.") }
            if it.kind == .button, let o = it.opens, !o.isEmpty {
                if o == "surface:\(id)" { out.append("\(name) opens this surface, which is already showing.") }
                else if !opensExists(o) { out.append("\(name) opens \(o.hasPrefix("surface:") ? "a surface" : "a deck") that isn't in the library (\(o)).") }
                if min(it.width, it.height) < 44 { out.append("\(name) is smaller than 44 points, which is hard to hit with a finger.") }
            } else if it.kind == .list {
                let l = it.list
                if (l?.stateKey ?? "").isEmpty { out.append("\(name) has no state key to take its rows from.") }
                if let c = l?.commandID, !c.isEmpty {
                    if !commandExists(String(c.split(separator: "#").first ?? "")) { out.append("\(name) runs \(c), which isn't in the library.") }
                } else {
                    out.append("\(name) doesn't run a command yet.")
                }
                if min(it.width, it.height) < 44 { out.append("\(name) is smaller than 44 points, which is hard to hit with a finger.") }
            } else if it.kind.runsCommand {
                if let c = it.commandID, !c.isEmpty {
                    if !commandExists(String(c.split(separator: "#").first ?? "")) { out.append("\(name) runs \(c), which isn't in the library.") }
                } else {
                    out.append("\(name) doesn't run a command yet.")
                }
                if min(it.width, it.height) < 44 { out.append("\(name) is smaller than 44 points, which is hard to hit with a finger.") }
            }
            if it.kind == .fader, let c = it.releaseCommandID, !c.isEmpty, !commandExists(String(c.split(separator: "#").first ?? "")) {
                out.append("\(name) runs \(c) when let go, which isn't in the library.")
            }
            if it.kind == .fader, let k = it.valueKey, !k.isEmpty, k.contains(where: { $0.isWhitespace || $0 == "{" || $0 == "}" }) {
                out.append("\(name) keeps its value in \"\(k)\", which isn't a usable state key: use letters, digits and dots, such as mix.vocal.")
            }
        }
        out += presetProblems
        let solid = items.filter { $0.kind != .group && $0.kind != .image }
        for (i, a) in solid.enumerated() {
            for b in solid[(i + 1)...] where a.overlaps(b) {
                out.append("\(a.label.isEmpty ? "A \(a.kind.rawValue)" : "\"\(a.label)\"") overlaps \(b.label.isEmpty ? "a \(b.kind.rawValue)" : "\"\(b.label)\"").")
            }
        }
        return out
    }
}

// MARK: Presets

extension SurfacePreset {
    /// What a value typed in the designer means: a number, true or false as such; anything else as text.
    public static func value(typed: String) -> JSONValue {
        let t = typed.trimmingCharacters(in: .whitespaces)
        if t == "true" { return .bool(true) }
        if t == "false" { return .bool(false) }
        if let n = Double(t), !t.isEmpty, t.first != "+", !t.lowercased().contains("e"), !t.contains("n") { return .number(n) }
        return .string(typed)
    }

    /// A value as the designer shows it in a text field.
    public static func text(_ value: JSONValue) -> String { value.stringValue ?? value.description }
}

extension Surface {
    /// The keys the presets set, in the order they first appear: the columns of the designer's preset table.
    public var presetKeys: [String] {
        var seen = Set<String>(), out: [String] = []
        for p in presets { for k in p.values.keys.sorted() where seen.insert(k).inserted { out.append(k) } }
        return out
    }

    /// Adds a preset after the others, named "Preset n" with the first free n, with the last preset's values to edit.
    @discardableResult public mutating func addPreset() -> String {
        var n = presets.count + 1
        while presets.contains(where: { $0.name == "Preset \(n)" }) { n += 1 }
        presets.append(SurfacePreset(name: "Preset \(n)", values: presets.last?.values ?? [:]))
        return "Preset \(n)"
    }

    /// Sets a key in every preset that doesn't have it yet, so a new column starts filled.
    public mutating func addPresetKey(_ key: String, value: JSONValue = .string("")) {
        for i in presets.indices where presets[i].values[key] == nil { presets[i].values[key] = value }
    }

    public mutating func removePresetKey(_ key: String) {
        for i in presets.indices { presets[i].values[key] = nil }
    }

    /// Names a phone can't tell apart, and keys only some presets set: on the others, {{key}} shows as typed.
    public var presetProblems: [String] {
        var out: [String] = [], names = Set<String>()
        for p in presets {
            let name = p.name.trimmingCharacters(in: .whitespaces)
            if name.isEmpty { out.append("A preset has no name, so phones show a blank button for it.") }
            else if !names.insert(name).inserted { out.append("Two presets are called \(name): phones can't tell them apart.") }
        }
        let keys = presetKeys
        for p in presets {
            let name = p.name.trimmingCharacters(in: .whitespaces)
            let missing = keys.filter { p.values[$0] == nil }
            if !missing.isEmpty, !name.isEmpty {
                out.append("\(name) doesn't set \(missing.joined(separator: ", ")), so labels and inputs that use \(missing.count == 1 ? "it" : "them") get nothing from this preset.")
            }
            for k in p.values.keys where k.isEmpty || k.contains(where: { $0.isWhitespace || $0 == "{" || $0 == "}" }) {
                out.append("\(name.isEmpty ? "A preset" : name) sets \"\(k)\", which {{…}} can't name: use letters, digits and dots.")
            }
        }
        return out
    }
}

/// Phones send fader moves many times a second. The first value runs at once; the rest of each window are
/// replaced by the latest, which runs when the window ends. The same rule as MIDI faders on triggers.
public final class LatestValueGate<Value: Sendable>: @unchecked Sendable {
    public let window: TimeInterval
    private let lock = NSLock()
    private var lastRun: [String: Date] = [:]
    private var pending: [String: Value] = [:]

    public init(window: TimeInterval = 0.06) { self.window = window }

    public enum Decision: Equatable { case runNow, wait(TimeInterval), merged }

    /// What to do with a new value: run it now, schedule `flush` after the wait, or nothing (a flush is already due).
    public func submit(_ key: String, _ value: Value, now: Date = Date()) -> Decision {
        lock.lock(); defer { lock.unlock() }
        if pending[key] != nil { pending[key] = value; return .merged }
        if let last = lastRun[key], now.timeIntervalSince(last) < window {
            pending[key] = value
            return .wait(window - now.timeIntervalSince(last))
        }
        lastRun[key] = now
        return .runNow
    }

    /// The latest value held back for this key, if any. Call when a wait ends.
    public func flush(_ key: String, now: Date = Date()) -> Value? {
        lock.lock(); defer { lock.unlock() }
        guard let v = pending.removeValue(forKey: key) else { return nil }
        lastRun[key] = now
        return v
    }
}

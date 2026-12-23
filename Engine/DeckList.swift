import Foundation

/// A deck whose free keys come from a list in live state: one key per item, each running the same command with
/// that item as its inputs. A script, a State set step or OSC feedback fills the list, such as
/// `state.set("protools.markers", ["Verse", "Chorus"])`, and every Stream Deck and phone follows it.
/// When the list is longer than the free keys, the last free key is More, which pages on and wraps round.
public struct DeckList: Codable, Hashable, Sendable {
    /// The state key holding the list: an array of strings or numbers, or of objects with a title or name.
    public var stateKey: String
    /// What each item's key runs. It gets `{{item}}` (the item: a string, or an object's id, value or title),
    /// `{{itemTitle}}`, `{{itemIndex}}` (from 1), `{{itemIndex0}}` (from 0) and, for an object, each of its fields.
    public var commandID: String
    public var icon: String?
    public var color: String?
    public var textColor: String?
    /// What the first free key says while the list is empty or missing.
    public var emptyLabel: String?
    /// More inputs for each key's command, filled from the item: `{"track": "{{itemIndex}}"}` gives a command that
    /// takes a track number the item's place in the list. A value that is only `{{name}}` keeps its kind, so a number stays a number.
    public var inputs: [String: JSONValue]?
    /// Lights the key whose item is the one a state key names, such as the selected track. `selectedValue` says
    /// what to compare with the key's value: `{{itemTitle}}` unless set, or `{{itemIndex0}}` for an app that
    /// numbers from 0, as AbletonOSC does.
    public var selectedKey: String?
    public var selectedValue: JSONValue?
    /// Gives each item a column of keys instead of one key, top to bottom, such as a track's solo, mute and record
    /// arm. Items fill the columns whose top keys are all free; back and More go on the first free keys elsewhere.
    public var parts: [Part]?

    /// One key of an item's column. It runs its own command with the item's inputs, and shows the item's own state.
    public struct Part: Codable, Hashable, Sendable {
        public var commandID: String
        public var icon: String?
        /// The item's field that lights the key when it's true, such as "soloed".
        public var litBy: String?
        public var litColor: String?
        public var litTextColor: String?
        /// A field that must be true for the item to have this key at all, such as "armable".
        public var onlyIf: String?

        public init(commandID: String, icon: String? = nil, litBy: String? = nil, litColor: String? = nil, litTextColor: String? = nil, onlyIf: String? = nil) {
            self.commandID = commandID; self.icon = icon; self.litBy = litBy; self.litColor = litColor; self.litTextColor = litTextColor; self.onlyIf = onlyIf
        }
    }

    public init(stateKey: String, commandID: String, icon: String? = nil, color: String? = nil, textColor: String? = nil, emptyLabel: String? = nil,
                inputs: [String: JSONValue]? = nil) {
        self.stateKey = stateKey; self.commandID = commandID; self.icon = icon; self.color = color; self.textColor = textColor; self.emptyLabel = emptyLabel
        self.inputs = inputs
    }

    /// How a selected item's key looks: the accent, as a lit key on a deck.
    public static let selectedColor = "#4A3A12", selectedTextColor = "#F2A93B"

    /// One entry of the list, as a key shows and runs it.
    public struct Item: Hashable, Sendable {
        public var title: String
        public var inputs: [String: JSONValue]
    }

    /// The items in `state`, in order. Entries with nothing to show (null, empty text, arrays) are left out, and
    /// `itemIndex` is still the entry's place in the whole list, so it matches the app's track or marker number.
    /// The fields of the list's object items in `state`, such as number, sorted, for a row's inputs and its lit
    /// value to name. The title fields are left out: {{itemTitle}} stands for them.
    public func fields(in state: [String: JSONValue]) -> [String] {
        guard case .array(let raw)? = state[stateKey] else { return [] }
        var out: Set<String> = []
        for case .object(let o) in raw { out.formUnion(o.keys) }
        return out.subtracting(["title", "name", "label"]).sorted()
    }

    /// The command's inputs that nothing fills when a row runs it: not set from the row, with no default, and not one
    /// of the row's own names (item, itemTitle, itemIndex, itemIndex0). Each would be asked for on the Mac at every
    /// tap, unless the items happen to carry a field of that name. A preset's inputs aren't known here, so a command
    /// run with a preset reports none.
    public func unfilledInputs(_ command: Command) -> [CommandInput] {
        if commandID.contains("#") { return [] }
        let own: Set<String> = ["item", "itemTitle", "itemIndex", "itemIndex0"]
        return command.inputs.filter { $0.defaultValue == nil && inputs?[$0.key] == nil && !own.contains($0.key) }
    }

    /// One lint line per unfilled input, naming where the list is.
    public func unfilledInputProblems(_ command: Command, where place: String) -> [String] {
        unfilledInputs(command).map {
            "\(place) runs \(command.name) for a row, but no row fills its \(Self.quoted($0.prompt)) input, so every tap would stop to ask for it on the Mac. Set it from the row, such as {{itemTitle}} or one of the items' fields."
        }
    }

    static func quoted(_ s: String) -> String { "\u{201C}\(s)\u{201D}" }

    public func items(in state: [String: JSONValue]) -> [Item] {
        guard case .array(let raw)? = state[stateKey] else { return [] }
        var out: [Item] = []
        for (index, v) in raw.enumerated() {
            var inputs: [String: JSONValue] = [:]
            let title: String, item: JSONValue
            switch v {
            case .object(let o):
                guard let t = (o["title"] ?? o["name"] ?? o["label"] ?? o["id"] ?? o["value"])?.stringValue, !t.isEmpty else { continue }
                title = t
                item = o["id"] ?? o["value"] ?? .string(t)
                inputs = o
            case .string, .number, .bool:
                guard let t = v.stringValue, !t.isEmpty else { continue }
                title = t; item = v
            default: continue
            }
            inputs["item"] = item
            inputs["itemTitle"] = .string(title)
            inputs["itemIndex"] = .number(Double(index + 1))
            inputs["itemIndex0"] = .number(Double(index))
            for (k, template) in self.inputs ?? [:] { inputs[k] = Self.fill(template, inputs) }
            out.append(Item(title: title, inputs: inputs))
        }
        return out
    }
}

extension DeckList {
    /// The items with whether each is the selected one, for a surface's list: the same test that lights a list
    /// deck's key.
    public func rows(in state: [String: JSONValue]) -> [(item: Item, selected: Bool)] {
        items(in: state).map { item in
            guard let key = selectedKey, !key.isEmpty else { return (item, false) }
            let value = DeckList.fill(selectedValue ?? "{{itemTitle}}", item.inputs)
            return (item, StateRule(key: key, equals: value).matches(state))
        }
    }
}

extension DeckList {
    static func fill(_ template: JSONValue, _ values: [String: JSONValue]) -> JSONValue {
        guard case .string(let t) = template, t.contains("{{") else { return template }
        let whole = t.trimmingCharacters(in: .whitespaces)
        if whole.hasPrefix("{{"), whole.hasSuffix("}}"), whole.dropFirst(2).dropLast(2).allSatisfy({ $0 != "{" && $0 != "}" }),
           let v = values[whole.dropFirst(2).dropLast(2).trimmingCharacters(in: .whitespaces)] { return v }
        var out = t
        for (k, v) in values { out = out.replacingOccurrences(of: "{{\(k)}}", with: v.stringValue ?? "") }
        return .string(out)
    }
}

extension Deck {
    /// The state key holding which page of its list the deck shows, from 0.
    public var listPageKey: String { "deck.\(id).listPage" }

    /// The keys a list fills: every key without a button of its own, except a sub-deck's Back key.
    public var listPositions: [Int] {
        let back = backPosition
        return (0..<capacity).filter { pos in pos != back && button(at: pos) == nil }
    }

    /// For a list with `parts`: the columns items go in, and the free keys left over for paging.
    func bankLayout(_ parts: Int) -> (columns: [Int], spare: [Int]) {
        let free = Set(listPositions)
        guard parts > 0, parts <= rows else { return ([], []) }
        let cols = (0..<columns).filter { c in (0..<parts).allSatisfy { free.contains($0 * columns + c) } }
        let used = Set(cols.flatMap { c in (0..<parts).map { $0 * columns + c } })
        return (cols, free.subtracting(used).sorted())
    }

    /// The columns a page of a bank fills, and where its paging keys go. A deck with no spare key gives its last
    /// column to More when the items don't fit.
    func bankPage(_ parts: Int, items n: Int) -> (columns: [Int], back: Int?, more: Int?) {
        let (cols, spare) = bankLayout(parts)
        guard n > cols.count else { return (cols, nil, nil) }
        if spare.count > 1 { return (cols, spare[0], spare[1]) }
        if let only = spare.first { return (cols, nil, only) }
        guard cols.count > 1, let last = cols.last else { return (cols, nil, nil) }
        return (Array(cols.dropLast()), nil, last)
    }

    /// How many pages the list needs, at least 1.
    public func listPageCount(state: [String: JSONValue]) -> Int {
        guard let list else { return 1 }
        if let parts = list.parts, !parts.isEmpty {
            let n = list.items(in: state).count
            let page = bankPage(parts.count, items: n)
            guard page.more != nil, !page.columns.isEmpty else { return 1 }
            return (n + page.columns.count - 1) / page.columns.count
        }
        let free = listPositions.count, n = list.items(in: state).count
        guard free > 1, n > free else { return 1 }
        return (n + free - 2) / (free - 1)
    }

    /// The deck as it shows now: its own buttons, with the list's keys in the free positions for the page in
    /// `state`. A deck without a list is returned as it is.
    public func expanded(state: [String: JSONValue]) -> Deck {
        guard let list else { return self }
        var d = self
        let free = listPositions
        guard !free.isEmpty else { return d }
        let items = list.items(in: state)
        if items.isEmpty {
            d.buttons.append(DeckButton(id: "list-empty", position: free[0], label: list.emptyLabel ?? "Nothing listed yet", textColor: "#A9AFB6"))
            d.buttons.sort { $0.position < $1.position }
            return d
        }
        let pages = listPageCount(state: state)
        if let parts = list.parts, !parts.isEmpty {
            let layout = bankPage(parts.count, items: items.count)
            let page = min(max(state[listPageKey]?.intValue ?? 0, 0), pages - 1)
            for (slot, item) in items.dropFirst(page * layout.columns.count).prefix(layout.columns.count).enumerated() {
                for (row, part) in parts.enumerated() {
                    if let need = part.onlyIf, item.inputs[need] != .bool(true) { continue }
                    let lit = part.litBy.map { item.inputs[$0] == .bool(true) } ?? false
                    var b = DeckButton(id: "list-\(page * layout.columns.count + slot)-\(row)", position: row * columns + layout.columns[slot],
                                       label: item.title, commandID: part.commandID, icon: part.icon ?? list.icon,
                                       color: lit ? part.litColor ?? DeckList.selectedColor : list.color,
                                       textColor: lit ? part.litTextColor ?? DeckList.selectedTextColor : list.textColor)
                    b.inputs = item.inputs
                    d.buttons.append(b)
                }
            }
            for (pos, step) in [(layout.back, -1), (layout.more, 1)] {
                guard let pos, pages > 1 else { continue }
                var b = DeckButton(id: step > 0 ? "list-more" : "list-back", position: pos, label: step > 0 ? "More \(page + 1)/\(pages)" : "Previous",
                                   icon: step > 0 ? "sf:chevron.right" : "sf:chevron.left", color: "#33373D", textColor: "#F2A93B")
                b.pageStep = step
                d.buttons.append(b)
            }
            d.buttons.sort { $0.position < $1.position }
            return d
        }
        let perPage = pages > 1 ? free.count - 1 : free.count
        let page = pages > 1 ? min(max(state[listPageKey]?.intValue ?? 0, 0), pages - 1) : 0
        for (slot, item) in items.dropFirst(page * perPage).prefix(perPage).enumerated() {
            var b = DeckButton(id: "list-\(page * perPage + slot)", position: free[slot], label: item.title, commandID: list.commandID,
                               icon: list.icon, color: list.color, textColor: list.textColor)
            b.inputs = item.inputs
            if let key = list.selectedKey, !key.isEmpty {
                let value = DeckList.fill(list.selectedValue ?? "{{itemTitle}}", item.inputs)
                b.stateRules = [StateRule(key: key, equals: value, color: DeckList.selectedColor, textColor: DeckList.selectedTextColor)]
            }
            d.buttons.append(b)
        }
        if pages > 1 {
            var more = DeckButton(id: "list-more", position: free[free.count - 1], label: "More \(page + 1)/\(pages)", icon: "sf:chevron.right",
                                  color: "#33373D", textColor: "#F2A93B")
            more.pageStep = 1
            d.buttons.append(more)
        }
        d.buttons.sort { $0.position < $1.position }
        return d
    }

    /// The page after pressing a key with `pageStep`, wrapping round.
    public func listPage(after step: Int, state: [String: JSONValue]) -> Int {
        let pages = listPageCount(state: state)
        let now = min(max(state[listPageKey]?.intValue ?? 0, 0), pages - 1)
        return ((now + step) % pages + pages) % pages
    }

    /// Problems lint and the deck designer report for the list.
    public func listProblems(commandExists: (String) -> Bool) -> [String] {
        guard let list else { return [] }
        var out: [String] = []
        let key = list.stateKey.trimmingCharacters(in: .whitespaces)
        if key.isEmpty { out.append("\(name) fills keys from a list but doesn't name its state key.") }
        else if key.contains(where: { $0.isWhitespace || $0 == "{" || $0 == "}" }) { out.append("\(name) reads its list from \"\(key)\", which isn't a usable state key: use letters, digits and dots.") }
        let cmd = String(list.commandID.split(separator: "#").first ?? "")
        if cmd.isEmpty { out.append("\(name)'s list keys don't run a command yet.") }
        else if !commandExists(cmd) { out.append("\(name)'s list keys run \(list.commandID), which isn't in the library.") }
        if let parts = list.parts, !parts.isEmpty {
            for id in parts.map(\.commandID) where !commandExists(String(id.split(separator: "#").first ?? "")) {
                out.append("\(name)'s list keys run \(id.isEmpty ? "no command" : id), which isn't in the library.")
            }
            if bankLayout(parts.count).columns.isEmpty {
                out.append("\(name) has no column with its top \(parts.count) keys free, so its list has nowhere to go: clear some keys, or make the deck bigger.")
            }
            return out
        }
        if listPositions.count < 2 { out.append("\(name) has \(listPositions.isEmpty ? "no free keys" : "one free key") for its list: clear some keys, or make the deck bigger.") }
        return out
    }
}

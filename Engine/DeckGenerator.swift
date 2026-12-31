import Foundation

/// Makes a deck from a list of commands, such as every command with a tag or the ones a search found: a key per
/// command, lit while it runs. When there are more commands than keys, the last key is More, which opens the next
/// page; each page after the first opens from the one before, so its Back key returns there.
public enum DeckGenerator {
    public struct Entry: Hashable, Sendable {
        public var commandID: String
        public var label: String
        public var icon: String?
        public init(commandID: String, label: String, icon: String? = nil) { self.commandID = commandID; self.label = label; self.icon = icon }
    }

    /// The green that the starter packs' keys light while their command runs.
    public static let runningColor = StateRule.runningColor, runningTextColor = StateRule.runningTextColor

    public static func entries(_ commands: [Command]) -> [Entry] {
        commands.map { Entry(commandID: $0.id, label: $0.name, icon: $0.icon) }
    }

    /// The decks: the first is top-level, the rest are its pages. IDs come from `id`, such as "tag-sdk", "tag-sdk-2".
    public static func decks(id: String, name: String, entries: [Entry], rows: Int = 3, columns: Int = 5, app: String? = nil) -> [Deck] {
        let capacity = max(1, rows * columns)
        guard !entries.isEmpty else { return [Deck(id: id, name: name, rows: rows, columns: columns, app: app)] }
        guard entries.count > capacity, capacity >= 3 else {
            return [Deck(id: id, name: name, rows: rows, columns: columns, app: app, buttons: keys(Array(entries.prefix(capacity)), deckID: id))]
        }
        // The first page keeps the last key for More; later pages also leave one for Back.
        var pages: [[Entry]] = [Array(entries.prefix(capacity - 1))]
        var rest = Array(entries.dropFirst(capacity - 1))
        while !rest.isEmpty {
            let fitsAll = rest.count <= capacity - 1
            let take = fitsAll ? rest.count : capacity - 2
            pages.append(Array(rest.prefix(take)))
            rest.removeFirst(take)
        }
        return pages.enumerated().map { i, page in
            let deckID = i == 0 ? id : "\(id)-\(i + 1)"
            var d = Deck(id: deckID, name: i == 0 ? name : "\(name) \(i + 1) of \(pages.count)", rows: rows, columns: columns, app: app,
                         buttons: keys(page, deckID: deckID), parentID: i == 0 ? nil : (i == 1 ? id : "\(id)-\(i)"))
            if i + 1 < pages.count {
                let morePosition = i == 0 ? capacity - 1 : capacity - 2
                d.buttons.append(DeckButton(id: "\(deckID)-more", position: morePosition, label: "More", subDeckID: "\(id)-\(i + 2)", icon: "sf:chevron.right"))
            }
            return d
        }
    }

    static func keys(_ entries: [Entry], deckID: String) -> [DeckButton] {
        entries.enumerated().map { i, e in
            var b = DeckButton(id: "\(deckID)-\(i)", position: i, label: e.label, commandID: e.commandID, icon: e.icon)
            b.stateRules = [StateRule(key: "command.\(CommandRef(e.commandID).commandID).running", equals: true,
                                      color: runningColor, textColor: runningTextColor)]
            return b
        }
    }

    /// An ID for a deck made from a tag, such as "tag-sdk", that doesn't clash with `taken`.
    public static func id(forTag tag: String, taken: Set<String>) -> String {
        let slug = tag.lowercased().map { $0.isLetter || $0.isNumber ? $0 : "-" }.reduce(into: "") { s, c in
            if !(c == "-" && s.hasSuffix("-")) { s.append(c) }
        }.trimmingCharacters(in: CharacterSet(charactersIn: "-"))
        let base = "tag-" + (slug.isEmpty ? "deck" : slug)
        if !taken.contains(base) { return base }
        var n = 2
        while taken.contains("\(base)-\(n)") || taken.contains("\(base)-\(n)-2") { n += 1 }
        return "\(base)-\(n)"
    }

    /// A deck name from a tag: "sdk" becomes "SDK", "mixing" becomes "Mixing".
    public static func name(forTag tag: String) -> String {
        let t = tag.trimmingCharacters(in: .whitespaces)
        if t.count <= 3 { return t.uppercased() }
        return t.prefix(1).uppercased() + t.dropFirst()
    }

    /// The app the commands share, if they all have the same one.
    public static func sharedApp(_ commands: [Command]) -> String? {
        let apps = Set(commands.map { $0.app ?? "" })
        guard apps.count == 1, let only = apps.first, !only.isEmpty else { return nil }
        return only
    }
}

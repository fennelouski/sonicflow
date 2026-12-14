import Foundation

/// The setup tour's "make your own" card: pick an app and one of its menu items, and get a real two-step
/// macro (bring the app forward, choose the menu item) saved in the personal library. Only menu items
/// that open a window or a folder are offered, so a first try can't change a session.
public enum FirstCommand {
    public struct Choice: Hashable, Sendable, Identifiable {
        public var app: String
        public var path: [String]
        public var id: String { ([app] + path).joined(separator: "/") }
        /// "Go > Downloads"
        public var menuTitle: String { path.joined(separator: " > ") }
        public init(app: String, path: [String]) { self.app = app; self.path = path }
    }

    public static let finder = "com.apple.finder"

    /// Menu items that only show something. DAW items come from the starter packs' own commands.
    static let safe: [String: [[String]]] = [
        finder: [["Go", "Home"], ["Go", "Desktop"], ["Go", "Documents"], ["Go", "Downloads"], ["Go", "Applications"]],
        "com.avid.ProTools": [["Window", "Memory Locations"], ["Window", "Color Palette"]],
        "com.apple.logic10": [["Window", "Open Mixer"]],
    ]

    /// Apps to offer: the DAWs picked during setup that have safe items, then Finder, which is always there.
    public static func apps(daws: [String]) -> [String] {
        var out = daws.filter { safe[$0] != nil && $0 != finder }
        out.append(finder)
        return out
    }

    public static func choices(app: String) -> [Choice] {
        (safe[app] ?? []).map { Choice(app: app, path: $0) }
    }

    /// A name like "Finder: Downloads".
    public static func suggestedName(_ c: Choice) -> String {
        "\(AppNames.display(c.app)): \(c.path.last ?? "")"
    }

    /// The macro. Its ID is new each time, so making two never replaces the first.
    public static func make(_ c: Choice, name: String? = nil) -> Command {
        let title = name?.trimmingCharacters(in: .whitespaces).isEmpty == false ? name! : suggestedName(c)
        return Command(name: title, app: c.app, tags: ["my first command"],
                       summary: "Made during setup: brings \(AppNames.display(c.app)) forward and chooses \(c.menuTitle).",
                       steps: [Step(action: "app.activate", ["app": .string(c.app)]),
                               Step(action: "menu.click", ["app": .string(c.app), "path": .array(c.path.map { .string($0) })])])
    }

    /// The deck to put a first command on: the app's own deck, as it shows when the app comes forward, if it
    /// has a free key; else a "My commands" deck, made if there isn't one. Returns the deck with the command
    /// on its first free key, ready to save, or nil when it's already on a deck.
    public static func placeOnDeck(_ command: Command, decks: [Deck]) -> Deck? {
        if decks.contains(where: { $0.buttons.contains { $0.commandID == command.id } }) { return nil }
        let top = decks.filter { $0.parentID == nil }
        let appDeck = command.app.flatMap { app in Deck.forContext(top, bundleID: app, windowTitle: nil) }
        var deck = [appDeck, top.first { $0.name == myDeckName }].compactMap { $0 }.first { $0.firstFreePosition != nil }
            ?? Deck(name: myDeckName, rows: 3, columns: 5)
        guard let pos = deck.firstFreePosition else { return nil }
        deck.assign(commandID: command.id, label: command.name, at: pos)
        return deck
    }

    public static let myDeckName = "My commands"
}

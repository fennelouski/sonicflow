import Foundation

/// What installing a new version of a pack changes, shown before Update: commands and decks added,
/// removed, changed or renamed, new permissions and label fixes, the pack's own notes since the
/// installed version, and the user's own things that point at commands the update removes.
public struct PackDiff: Equatable, Sendable {
    public struct Item: Equatable, Sendable { public var id: String; public var name: String }
    public struct Rename: Equatable, Sendable { public var id: String; public var from: String; public var to: String }

    /// One side of the comparison: a pack's manifest, commands, decks and label fixes.
    public struct Side: Sendable {
        public var manifest: PackManifest
        public var commands: [Command]
        public var decks: [Deck]
        public var fixes: [LabelFix]
        public init(manifest: PackManifest, commands: [Command], decks: [Deck], fixes: [LabelFix] = []) {
            self.manifest = manifest; self.commands = commands; self.decks = decks; self.fixes = fixes
        }
    }

    /// The user's own things that can point at a pack's commands.
    public struct References: Sendable {
        public var triggers: [Trigger]
        /// Decks that aren't from this pack.
        public var decks: [Deck]
        /// Command IDs with presets in personal/my-presets.json.
        public var myPresetCommands: [String]
        public init(triggers: [Trigger] = [], decks: [Deck] = [], myPresetCommands: [String] = []) {
            self.triggers = triggers; self.decks = decks; self.myPresetCommands = myPresetCommands
        }
    }

    public var fromVersion: String
    public var toVersion: String
    public var added: [Item] = []
    public var removed: [Item] = []
    /// Same ID, different steps, inputs or settings.
    public var changed: [Item] = []
    public var renamed: [Rename] = []
    public var decksAdded: [Item] = []
    public var decksRemoved: [Item] = []
    public var decksChanged: [Item] = []
    public var newPermissions: [String] = []
    public var newFixes = 0
    /// The pack's notes for versions after the installed one, newest first.
    public var notes: [PackManifest.Change] = []
    /// One line each: "Trigger Ctrl-1 runs Open insert 3, which this update removes."
    public var brokenReferences: [String] = []

    public var isDowngrade: Bool { VersionRequirement.compare(toVersion, fromVersion) < 0 }
    public var hasChanges: Bool {
        !(added.isEmpty && removed.isEmpty && changed.isEmpty && renamed.isEmpty && decksAdded.isEmpty && decksRemoved.isEmpty
          && decksChanged.isEmpty && newPermissions.isEmpty && newFixes == 0)
    }

    public static func compare(installed old: Side, update new: Side, references: References = References()) -> PackDiff {
        var d = PackDiff(fromVersion: old.manifest.version, toVersion: new.manifest.version)
        let oldCmds = Dictionary(old.commands.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let newCmds = Dictionary(new.commands.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        for c in new.commands.sorted(by: byName) {
            guard let was = oldCmds[c.id] else { d.added.append(Item(id: c.id, name: c.name)); continue }
            if was.name != c.name { d.renamed.append(Rename(id: c.id, from: was.name, to: c.name)) }
            var a = was, b = c
            a.name = ""; b.name = ""
            if (try? CommandFile.serialize(a)) != (try? CommandFile.serialize(b)) { d.changed.append(Item(id: c.id, name: c.name)) }
        }
        d.removed = old.commands.filter { newCmds[$0.id] == nil }.sorted(by: byName).map { Item(id: $0.id, name: $0.name) }

        let oldDecks = Dictionary(old.decks.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let newDecks = Dictionary(new.decks.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        for deck in new.decks.sorted(by: { $0.name < $1.name }) {
            guard let was = oldDecks[deck.id] else { d.decksAdded.append(Item(id: deck.id, name: deck.name)); continue }
            if was != deck { d.decksChanged.append(Item(id: deck.id, name: deck.name)) }
        }
        d.decksRemoved = old.decks.filter { newDecks[$0.id] == nil }.sorted { $0.name < $1.name }.map { Item(id: $0.id, name: $0.name) }

        let used: (Side) -> Set<String> = { s in s.commands.reduce(into: Set(s.manifest.permissions)) { $0.formUnion($1.sensitivePermissions) } }
        d.newPermissions = used(new).subtracting(used(old)).sorted()
        d.newFixes = Set(new.fixes).subtracting(old.fixes).count
        d.notes = (new.manifest.changes ?? [])
            .filter { VersionRequirement.compare($0.version, old.manifest.version) > 0 }
            .sorted { VersionRequirement.compare($0.version, $1.version) > 0 }

        // The user's things that would point at nothing.
        let gone = Dictionary(d.removed.map { ($0.id, $0.name) }, uniquingKeysWith: { a, _ in a })
        func target(_ ref: String?) -> String? { ref.flatMap { gone[String($0.split(separator: "#", maxSplits: 1).first ?? "")] } }
        for t in references.triggers {
            if let name = target(t.commandID) ?? target(t.leftCommandID) {
                d.brokenReferences.append("Trigger \(t.input.displayName) runs \(name), which this update removes.")
            }
        }
        for deck in references.decks.sorted(by: { $0.name < $1.name }) {
            for b in deck.buttons.sorted(by: { $0.position < $1.position }) {
                if let name = target(b.commandID) { d.brokenReferences.append("Deck \(deck.name), key \(b.position + 1) (\(b.label)) runs \(name), which this update removes.") }
            }
            for dial in deck.dials ?? [] {
                if let name = [dial.left, dial.right, dial.press, dial.touch].lazy.compactMap(target).first {
                    d.brokenReferences.append("Deck \(deck.name), dial \(dial.index + 1) runs \(name), which this update removes.")
                }
            }
        }
        for id in references.myPresetCommands.sorted() {
            if let name = gone[id] { d.brokenReferences.append("Your presets for \(name) will have no command to run.") }
        }
        return d
    }

    private static func byName(_ a: Command, _ b: Command) -> Bool {
        a.name.localizedStandardCompare(b.name) == .orderedAscending
    }

    /// Plain lines for the CLI and the review sheet.
    public var lines: [String] {
        var out: [String] = ["\(fromVersion) → \(toVersion)\(isDowngrade ? " (older than the one installed)" : "")"]
        for n in notes { out.append("What's new in \(n.version)\(n.date.map { ", \($0)" } ?? ""):"); out += n.notes.map { "  - \($0)" } }
        func list(_ title: String, _ items: [Item]) {
            guard !items.isEmpty else { return }
            out.append("\(title) (\(items.count)): " + items.prefix(12).map(\.name).joined(separator: ", ") + (items.count > 12 ? ", …" : ""))
        }
        list("New commands", added)
        list("Changed", changed)
        if !renamed.isEmpty { out.append("Renamed: " + renamed.map { "\($0.from) → \($0.to)" }.joined(separator: ", ")) }
        list("Removed", removed)
        list("New decks", decksAdded)
        list("Changed decks", decksChanged)
        list("Removed decks", decksRemoved)
        if !newPermissions.isEmpty { out.append("Newly uses: " + newPermissions.joined(separator: ", ")) }
        if newFixes > 0 { out.append("\(newFixes) new renamed label\(newFixes == 1 ? "" : "s")") }
        if !hasChanges { out.append("No commands or decks change.") }
        if !brokenReferences.isEmpty { out.append("Yours that need a new command:"); out += brokenReferences.map { "  - \($0)" } }
        return out
    }
}

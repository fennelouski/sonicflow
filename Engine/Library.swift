import Foundation

/// Where a library item came from. Personal wins over team when IDs match.
public enum Layer: Hashable, Sendable, CustomStringConvertible {
    case personal
    case pack(String)
    case team(String)

    public var description: String {
        switch self {
        case .personal: return "Personal"
        case .pack(let id): return "Pack \(id)"
        case .team(let name): return "Team \(name)"
        }
    }
    var rank: Int { switch self { case .personal: return 0; case .pack: return 1; case .team: return 2 } }
    var historyKey: String {
        switch self { case .personal: return "personal"; case .pack(let p): return "pack-\(p)"; case .team(let t): return "team-\(t)" }
    }
}

public struct LibraryItem<T: Sendable>: Sendable {
    public var value: T
    public var layer: Layer
    public var url: URL
    /// True when a personal item hides a team item with the same ID on this Mac.
    public var overridesTeam: Bool
}

/// A team library this Mac belongs to. A user can belong to several, one per studio they freelance at.
public struct TeamConfig: Codable, Hashable, Sendable, Identifiable {
    public enum Method: String, Codable, Sendable, CaseIterable { case sharedFolder, git, localNetwork }
    public enum Role: String, Codable, Sendable, CaseIterable { case admin, editor, member }
    public var id: String { name }
    public var name: String
    public var path: String
    public var method: Method
    public var role: Role
    public var gitRemote: String?
    public var gitBranch: String?

    public init(name: String, path: String, method: Method, role: Role = .member, gitRemote: String? = nil, gitBranch: String? = nil) {
        self.name = name; self.path = path; self.method = method; self.role = role; self.gitRemote = gitRemote; self.gitBranch = gitBranch
    }
}

public struct ChangeRecord: Codable, Hashable, Sendable {
    public var file: String
    public var layer: String
    public var author: String
    public var mac: String
    public var date: Date
    public var action: String
}

public struct SearchResult: Hashable, Sendable, Identifiable {
    public enum Kind: String, Sendable { case command, deck, pack, preset }
    public var kind: Kind
    public var id: String
    public var title: String
    public var subtitle: String
    public var score: Int
    public init(kind: Kind, id: String, title: String, subtitle: String, score: Int) {
        self.kind = kind; self.id = id; self.title = title; self.subtitle = subtitle; self.score = score
    }
}

/// The command library on disk. Everything is plain files: one file per command, deck, surface and theme.
public final class Library {
    public let root: URL
    public var author: String
    public var macName: String

    public private(set) var commands: [String: LibraryItem<Command>] = [:]
    public private(set) var decks: [String: LibraryItem<Deck>] = [:]
    public private(set) var surfaces: [String: LibraryItem<Surface>] = [:]
    public private(set) var packs: [String: (manifest: PackManifest, url: URL)] = [:]
    /// Renamed labels from fixes.json in the personal folder, each pack and each team.
    public private(set) var fixes: [LabelFix] = []
    public private(set) var teams: [TeamConfig] = []
    public private(set) var triggers: [Trigger] = []
    /// Files that failed to load, with the reason. Shown in Troubleshooting.
    public private(set) var loadErrors: [(url: URL, message: String)] = []

    public static let historyLimit = 20

    public init(root: URL, author: String = NSUserName(), macName: String = ProcessInfo.processInfo.hostName) {
        self.root = root
        self.author = author
        self.macName = macName
    }

    /// ~/Library/Application Support/SonicFlow
    public static var defaultRoot: URL {
        // For a test copy, so it leaves your own library alone.
        if let path = ProcessInfo.processInfo.environment["SONICFLOW_LIBRARY"], !path.isEmpty {
            return URL(fileURLWithPath: (path as NSString).expandingTildeInPath, isDirectory: true)
        }
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return base.appendingPathComponent(AppInfo.folderName, isDirectory: true)
    }

    public var personalURL: URL { root.appendingPathComponent("personal", isDirectory: true) }
    public var logsURL: URL { root.appendingPathComponent("logs", isDirectory: true) }
    public var historyURL: URL { root.appendingPathComponent("history", isDirectory: true) }
    public var teamsConfigURL: URL { root.appendingPathComponent("teams.json") }
    public var triggersURL: URL { personalURL.appendingPathComponent("triggers.json") }
    public var trustURL: URL { personalURL.appendingPathComponent("trust.json") }

    public func url(for layer: Layer) -> URL {
        switch layer {
        case .personal: return personalURL
        case .pack(let id): return personalURL.appendingPathComponent("packs/\(id)", isDirectory: true)
        case .team(let name):
            if let t = teams.first(where: { $0.name == name }) { return URL(fileURLWithPath: (t.path as NSString).expandingTildeInPath, isDirectory: true) }
            return root.appendingPathComponent("teams/\(name)", isDirectory: true)
        }
    }

    // MARK: Loading

    public func ensureLayout() throws {
        let fm = FileManager.default
        for sub in ["commands", "decks", "surfaces", "themes", "packs"] {
            try fm.createDirectory(at: personalURL.appendingPathComponent(sub), withIntermediateDirectories: true)
        }
        try fm.createDirectory(at: logsURL, withIntermediateDirectories: true)
        try fm.createDirectory(at: historyURL, withIntermediateDirectories: true)
    }

    public func reload() {
        commands = [:]; decks = [:]; surfaces = [:]; packs = [:]; fixes = []; loadErrors = []
        teams = (try? JSONDecoder().decode([TeamConfig].self, from: Data(contentsOf: teamsConfigURL))) ?? []

        var layers: [Layer] = [.personal]
        let packsDir = personalURL.appendingPathComponent("packs")
        for dir in (try? FileManager.default.contentsOfDirectory(at: packsDir, includingPropertiesForKeys: nil)) ?? [] {
            let manifestURL = dir.appendingPathComponent("pack.json")
            if let m = try? JSONDecoder().decode(PackManifest.self, from: Data(contentsOf: manifestURL)) {
                packs[m.id] = (m, dir)
                layers.append(.pack(dir.lastPathComponent))
            }
        }
        layers += teams.map { .team($0.name) }

        for layer in layers {
            let base = url(for: layer)
            let fixesURL = base.appendingPathComponent("fixes.json")
            if FileManager.default.fileExists(atPath: fixesURL.path) {
                do { fixes += try LabelFix.load(fixesURL) } catch { loadErrors.append((fixesURL, error.localizedDescription)) }
            }
            for file in Self.files(in: base.appendingPathComponent("commands"), ext: ["json", "js"]) {
                do { insert(try CommandFile.load(file), layer, file, into: &commands) }
                catch { loadErrors.append((file, error.localizedDescription)) }
            }
            for file in Self.files(in: base.appendingPathComponent("decks"), ext: ["json"]) {
                do { insert(try JSONDecoder().decode(Deck.self, from: Data(contentsOf: file)), layer, file, into: &decks) }
                catch { loadErrors.append((file, error.localizedDescription)) }
            }
            for file in Self.files(in: base.appendingPathComponent("surfaces"), ext: ["json"]) {
                do { insert(try JSONDecoder().decode(Surface.self, from: Data(contentsOf: file)), layer, file, into: &surfaces) }
                catch { loadErrors.append((file, error.localizedDescription)) }
            }
        }
        triggers = (try? JSONDecoder().decode([Trigger].self, from: Data(contentsOf: triggersURL))) ?? []
        // Your own presets on commands you can't edit, from a pack or a team, join the command's own.
        myPresets = (try? JSONValue.decode(Data(contentsOf: myPresetsURL)))?.objectValue?
            .mapValues { $0.arrayValue?.compactMap(CommandPreset.init(json:)) ?? [] }.filter { !$0.value.isEmpty } ?? [:]
        for (id, mine) in myPresets {
            guard var item = commands[id], item.layer != .personal else { continue }
            let taken = Set(item.value.presets.map(\.key))
            item.value.presets += mine.filter { !taken.contains($0.key) }
            commands[id] = item
        }
        pinnedPresets = (try? JSONDecoder().decode([String].self, from: Data(contentsOf: pinnedPresetsURL))) ?? []
    }

    // MARK: Image icons

    /// The largest image icon phones are sent. Bigger files still show on the Mac but not on phones.
    public static let iconMaxBytes = 512 * 1024
    public var iconsURL: URL { personalURL.appendingPathComponent("icons", isDirectory: true) }

    /// Keeps an image as a key icon in personal/icons and returns its name for a key's `icon`, relative to the
    /// library so it moves with it. The same picture saved twice gives the same file.
    public func addIcon(_ data: Data, name: String, ext: String = "png") throws -> String {
        let ext = ext.lowercased()
        guard ["png", "jpg", "jpeg", "gif", "webp"].contains(ext) else { throw FormatError.invalid("Icons must be PNG, JPEG, GIF or WebP, not .\(ext).") }
        guard !data.isEmpty, data.count <= Self.iconMaxBytes else {
            throw FormatError.invalid("That picture is \(data.count / 1024) KB. Icons can be up to \(Self.iconMaxBytes / 1024) KB, so phones can show them.")
        }
        let slug = name.lowercased().map { $0.isLetter || $0.isNumber ? String($0) : "-" }.joined()
            .split(separator: "-").prefix(6).joined(separator: "-")
        let file = "\(slug.isEmpty ? "icon" : slug)-\(SHA256.hex(data).prefix(8)).\(ext)"
        try FileManager.default.createDirectory(at: iconsURL, withIntermediateDirectories: true)
        let url = iconsURL.appendingPathComponent(file)
        if !FileManager.default.fileExists(atPath: url.path) { try data.write(to: url, options: .atomic) }
        return "personal/icons/" + file
    }

    // MARK: Pinned presets

    /// Presets you pinned, as references like `cmd#preset`, in the order you pinned them. Commands have
    /// `favorite`; presets live inside commands you may not be able to edit, so pins are kept here instead.
    public private(set) var pinnedPresets: [String] = []
    public var pinnedPresetsURL: URL { personalURL.appendingPathComponent("pinned-presets.json") }

    public func isPinned(_ ref: String) -> Bool { pinnedPresets.contains(ref) }

    /// Pins or unpins a preset. Only references that name a preset are kept.
    public func setPinned(_ ref: String, _ on: Bool) throws {
        guard CommandRef(ref).presetKey != nil else { return }
        var all = pinnedPresets.filter { $0 != ref }
        if on { all.append(ref) }
        try Self.encoder.encode(all).write(to: pinnedPresetsURL, options: .atomic)
        pinnedPresets = all
    }

    /// Pinned presets that still exist, ready to run or show: each carries its reference as its ID.
    public var pinnedListings: [Command] { pinnedPresets.compactMap(listing) }

    /// Presets you added to pack and team commands, by command ID. Kept in your personal folder, so they
    /// survive pack updates and team syncs.
    public private(set) var myPresets: [String: [CommandPreset]] = [:]
    public var myPresetsURL: URL { personalURL.appendingPathComponent("my-presets.json") }

    public func saveMyPresets(_ presets: [CommandPreset], for commandID: String) throws {
        var all = myPresets
        all[commandID] = presets.isEmpty ? nil : presets
        let json = JSONValue.object(all.mapValues { .array($0.map { $0.toJSON() }) })
        try JSONValue.encodeString(json, pretty: true).data(using: .utf8)!.write(to: myPresetsURL, options: .atomic)
        reload()
    }

    private func insert<T: Identifiable>(_ value: T, _ layer: Layer, _ url: URL, into dict: inout [String: LibraryItem<T>]) where T.ID == String {
        if let existing = dict[value.id] {
            if existing.layer.rank <= layer.rank {
                if case .team = layer { dict[value.id]?.overridesTeam = true }
                return
            }
            let overrides: Bool = { if case .team = existing.layer { return true }; return false }()
            dict[value.id] = LibraryItem(value: value, layer: layer, url: url, overridesTeam: overrides)
        } else {
            dict[value.id] = LibraryItem(value: value, layer: layer, url: url, overridesTeam: false)
        }
    }

    public static func files(in dir: URL, ext: Set<String>) -> [URL] {
        let items = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []
        return items.filter { ext.contains($0.pathExtension.lowercased()) && !$0.lastPathComponent.hasPrefix(".") && !$0.lastPathComponent.contains(".conflict-") }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    // MARK: Lookup

    /// The command an ID or a `commandID#preset` reference points at.
    public func command(_ id: String) -> Command? { commands[CommandRef(id).commandID]?.value }

    /// What to call a reference in lists: "New vocal track" or "New vocal track: Talkback".
    public func displayName(_ ref: String) -> String? {
        let r = CommandRef(ref)
        guard let c = commands[r.commandID]?.value else { return nil }
        guard let key = r.presetKey else { return c.name }
        return c.preset(key).map { c.applying($0).name } ?? "\(c.name): missing preset \(key)"
    }

    /// A command to list and run for a reference. For a preset, it's named for the preset and its ID is
    /// the reference itself, so running it by ID runs the preset.
    public func listing(_ ref: String) -> Command? {
        let r = CommandRef(ref)
        guard let c = commands[r.commandID]?.value else { return nil }
        guard let key = r.presetKey else { return c }
        guard let preset = c.preset(key) else { return nil }
        var listed = c.applying(preset)
        listed.id = ref
        return listed
    }

    /// True when a reference names a command that exists and, if it names a preset, that preset too.
    public func resolves(_ ref: String) -> Bool {
        let r = CommandRef(ref)
        guard let c = commands[r.commandID]?.value else { return false }
        return r.presetKey.map { c.preset($0) != nil } ?? true
    }
    public func deck(_ id: String) -> Deck? { decks[id]?.value }

    /// A deck by ID, else by name ignoring case, for steps and scripts that name one.
    public func findDeck(_ ref: String) -> Deck? {
        let r = ref.trimmingCharacters(in: .whitespaces)
        if let d = deck(r) { return d }
        return decks.values.map(\.value).sorted { $0.id < $1.id }.first { $0.name.compare(r, options: .caseInsensitive) == .orderedSame }
    }

    /// A surface by ID, "surface:" and an ID, or name (case ignored).
    public func findSurface(_ ref: String) -> Surface? {
        var r = ref.trimmingCharacters(in: .whitespaces)
        if r.hasPrefix("surface:") { r = String(r.dropFirst(8)) }
        if let s = surfaces[r]?.value { return s }
        return sortedSurfaces.first { $0.name.compare(r, options: .caseInsensitive) == .orderedSame }
    }

    public var sortedCommands: [Command] {
        commands.values.map(\.value).sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }
    public var sortedDecks: [Deck] {
        decks.values.map(\.value).sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }
    public var allTags: [String] { Array(Set(commands.values.flatMap(\.value.tags))).sorted() }

    // MARK: Saving

    @discardableResult
    public func save(_ command: Command, to layer: Layer = .personal) throws -> URL {
        // Writing over a file in another layer under a new name would leave a stale copy behind.
        let dir = url(for: layer).appendingPathComponent("commands", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let file = dir.appendingPathComponent(CommandFile.fileName(for: command))
        try write(Data(CommandFile.serialize(command).utf8), to: file, layer: layer)
        // A macro turned into a script (or back) changes extension.
        let other = dir.appendingPathComponent(command.id + (command.kind.isScript ? ".json" : ".js"))
        if FileManager.default.fileExists(atPath: other.path) { try? FileManager.default.removeItem(at: other) }
        reload()
        return file
    }

    @discardableResult
    public func save(_ deck: Deck, to layer: Layer = .personal) throws -> URL {
        let dir = url(for: layer).appendingPathComponent("decks", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let file = dir.appendingPathComponent("\(deck.id).json")
        try write(Self.encoder.encode(deck), to: file, layer: layer)
        reload()
        return file
    }

    @discardableResult
    public func save(_ surface: Surface, to layer: Layer = .personal) throws -> URL {
        let dir = url(for: layer).appendingPathComponent("surfaces", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let file = dir.appendingPathComponent("\(surface.id).json")
        try write(Self.encoder.encode(surface), to: file, layer: layer)
        reload()
        return file
    }

    /// Triggers that run a command, its presets included (`id#preset`).
    public func triggers(for commandID: String) -> [Trigger] {
        triggers.filter { $0.commandID == commandID || $0.commandID.hasPrefix(commandID + "#") }
    }

    /// Keyboard triggers already using this chord where it would apply: the same scope, or everywhere.
    public func hotkeyConflicts(_ chord: KeyChord, scope: TriggerScope = .global) -> [Trigger] {
        triggers.filter { t in
            guard t.enabled, case .hotkey(let c) = t.input, c == chord else { return false }
            return t.scope == scope || t.scope == .global || scope == .global
        }
    }

    public func saveTriggers(_ triggers: [Trigger]) throws {
        try FileManager.default.createDirectory(at: personalURL, withIntermediateDirectories: true)
        try Self.encoder.encode(triggers).write(to: triggersURL, options: .atomic)
        self.triggers = triggers
    }

    public func saveTeams(_ teams: [TeamConfig]) throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try Self.encoder.encode(teams).write(to: teamsConfigURL, options: .atomic)
        reload()
    }

    public func deleteCommand(_ id: String) throws {
        guard let item = commands[id] else { return }
        try snapshot(item.url, layer: item.layer)
        try FileManager.default.removeItem(at: item.url)
        logChange(file: item.url.lastPathComponent, layer: item.layer, action: "delete")
        reload()
    }

    public func deleteSurface(_ id: String) throws {
        guard let item = surfaces[id] else { return }
        try snapshot(item.url, layer: item.layer)
        try FileManager.default.removeItem(at: item.url)
        logChange(file: item.url.lastPathComponent, layer: item.layer, action: "delete")
        reload()
    }

    /// Surfaces by name, for the designer's list.
    public var sortedSurfaces: [Surface] { surfaces.values.map(\.value).sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending } }

    public func deleteDeck(_ id: String) throws {
        guard let item = decks[id] else { return }
        try snapshot(item.url, layer: item.layer)
        try FileManager.default.removeItem(at: item.url)
        logChange(file: item.url.lastPathComponent, layer: item.layer, action: "delete")
        reload()
    }

    /// "Promote to team" moves a personal command into the team library.
    public func promote(commandID: String, toTeam team: String) throws {
        guard let item = commands[commandID], item.layer == .personal else { return }
        try save(item.value, to: .team(team))
        try FileManager.default.removeItem(at: item.url)
        logChange(file: item.url.lastPathComponent, layer: .personal, action: "promote to \(team)")
        reload()
    }

    public static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        e.dateEncodingStrategy = .iso8601
        return e
    }()

    private func write(_ data: Data, to file: URL, layer: Layer) throws {
        if FileManager.default.fileExists(atPath: file.path) {
            if (try? Data(contentsOf: file)) == data { return }
            try snapshot(file, layer: layer)
        }
        try data.write(to: file, options: .atomic)
        logChange(file: file.lastPathComponent, layer: layer, action: "save")
    }

    // MARK: History

    func historyDir(for file: URL, layer: Layer) -> URL {
        historyURL.appendingPathComponent(layer.historyKey).appendingPathComponent(file.lastPathComponent, isDirectory: true)
    }

    /// Keeps the last 20 versions of each file. Git libraries get full history from git as well.
    func snapshot(_ file: URL, layer: Layer) throws {
        let dir = historyDir(for: file, layer: layer)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let stamp = Self.stampFormatter.string(from: Date())
        var dest = dir.appendingPathComponent("\(stamp).\(file.pathExtension)")
        var n = 1
        // Two saves in the same millisecond: "_01" sorts after "." so the newer one still sorts last.
        while FileManager.default.fileExists(atPath: dest.path) {
            dest = dir.appendingPathComponent("\(stamp)_\(String(format: "%02d", n)).\(file.pathExtension)"); n += 1
        }
        try FileManager.default.copyItem(at: file, to: dest)
        let versions = Self.files(in: dir, ext: [file.pathExtension])
        for old in versions.dropLast(Self.historyLimit) { try? FileManager.default.removeItem(at: old) }
    }

    public func history(forCommand id: String) -> [URL] {
        guard let item = commands[id] else { return [] }
        return Self.files(in: historyDir(for: item.url, layer: item.layer), ext: [item.url.pathExtension]).reversed()
    }

    /// One-click restore. The current version goes to history first, so a restore can be undone.
    public func restore(commandID id: String, from version: URL) throws {
        guard let item = commands[id] else { throw AutomationError.commandNotFound(id) }
        try write(Data(contentsOf: version), to: item.url, layer: item.layer)
        reload()
    }

    static let stampFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "yyyyMMdd'T'HHmmss.SSS"
        return f
    }()

    /// Every change records who made it, on which Mac and when.
    func logChange(file: String, layer: Layer, action: String) {
        let rec = ChangeRecord(file: file, layer: layer.description, author: author, mac: macName, date: Date(), action: action)
        guard var line = try? JSONEncoder.iso.encode(rec) else { return }
        line.append(0x0A)
        let url = historyURL.appendingPathComponent("changes.jsonl")
        try? FileManager.default.createDirectory(at: historyURL, withIntermediateDirectories: true)
        if let h = try? FileHandle(forWritingTo: url) {
            h.seekToEndOfFile(); h.write(line); try? h.close()
        } else {
            try? line.write(to: url)
        }
    }

    public func recentChanges(limit: Int = 50) -> [ChangeRecord] {
        let url = historyURL.appendingPathComponent("changes.jsonl")
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return [] }
        let dec = JSONDecoder.iso
        return text.split(separator: "\n").suffix(limit).compactMap { try? dec.decode(ChangeRecord.self, from: Data($0.utf8)) }.reversed()
    }

    // MARK: Used by

    public enum Reference: Hashable, Sendable {
        case deck(id: String, name: String, position: Int)
        case trigger(Trigger)
        case command(id: String, name: String)

        public var display: String {
            switch self {
            case .deck(_, let name, let p): return "\(name) deck, button \(p + 1)"
            case .trigger(let t): return "\(t.input.kindName) \(t.input.displayName)"
            case .command(_, let name): return "\(name) command"
            }
        }
    }

    /// Where a command is used: decks, triggers and other commands that run it.
    public func usedBy(_ commandID: String) -> [Reference] {
        var refs: [Reference] = []
        for d in sortedDecks {
            for b in d.buttons where b.commandID.map({ CommandRef($0).commandID }) == commandID { refs.append(.deck(id: d.id, name: d.name, position: b.position)) }
        }
        for t in triggers where CommandRef(t.commandID).commandID == commandID { refs.append(.trigger(t)) }
        for c in sortedCommands where c.id != commandID {
            if c.allSteps.contains(where: { $0.action == "flow.runCommand" && $0["command"]?.stringValue.map({ CommandRef($0).commandID }) == commandID }) {
                refs.append(.command(id: c.id, name: c.name))
            } else if case .cleanup(let cid) = c.onError, cid == commandID {
                refs.append(.command(id: c.id, name: c.name))
            }
        }
        return refs
    }

    public var unusedCommands: [Command] { sortedCommands.filter { usedBy($0.id).isEmpty } }

    // MARK: Search

    /// One search across commands, decks, presets and packs.
    public func search(_ query: String, limit: Int = 50) -> [SearchResult] {
        let q = query.trimmingCharacters(in: .whitespaces)
        var out: [SearchResult] = []
        for c in commands.values.map(\.value) {
            let hay = [c.name] + c.tags + [c.app.map(AppNames.display) ?? ""]
            if let s = FuzzyMatch.best(q, hay) {
                out.append(SearchResult(kind: .command, id: c.id, title: c.name, subtitle: c.app.map(AppNames.display) ?? "Any app", score: s + (c.favorite ? 5 : 0)))
            }
            for p in c.presets {
                guard let s = FuzzyMatch.best(q, [p.name, "\(c.name) \(p.name)"]) else { continue }
                let ref = CommandRef(commandID: c.id, presetKey: p.key).string
                out.append(SearchResult(kind: .preset, id: ref, title: c.applying(p).name,
                                        subtitle: "Preset of \(c.name)", score: s + (pinnedPresets.contains(ref) ? 5 : 0)))
            }
        }
        for d in decks.values.map(\.value) {
            if let s = FuzzyMatch.best(q, [d.name]) { out.append(SearchResult(kind: .deck, id: d.id, title: d.name, subtitle: "Deck", score: s)) }
        }
        for (id, p) in packs {
            if let s = FuzzyMatch.best(q, [p.manifest.name, p.manifest.app ?? ""]) {
                out.append(SearchResult(kind: .pack, id: id, title: p.manifest.name, subtitle: "Pack", score: s))
            }
        }
        return Array(out.sorted { $0.score != $1.score ? $0.score > $1.score : $0.title < $1.title }.prefix(limit))
    }

    // MARK: Pack trust

    /// Commands from imported packs that use shell or AppleScript need one review before first run.
    public func needsReview(_ command: Command) -> Bool {
        guard let item = commands[command.id], case .pack = item.layer, !command.sensitivePermissions.isEmpty else { return false }
        return !trusted.contains(Self.trustKey(command))
    }

    public var trusted: Set<String> {
        (try? JSONDecoder().decode(Set<String>.self, from: Data(contentsOf: trustURL))) ?? []
    }

    public func approve(_ command: Command) throws {
        var t = trusted
        t.insert(Self.trustKey(command))
        try Self.encoder.encode(t.sorted()).write(to: trustURL, options: .atomic)
    }

    /// Approval is tied to the file's content, so an edited command asks again.
    static func trustKey(_ c: Command) -> String {
        let text = (try? CommandFile.serialize(c)) ?? c.id
        return "\(c.id):\(SHA256.hex(Data(text.utf8)).prefix(16))"
    }
}

public enum AppInfo {
    /// The product has no final name yet (PRD open question). Change it here.
    public static let displayName = "SonicFlow"
    public static let folderName = "SonicFlow"
    public static let bundleID = "com.nathanfennel.SonicFlow"
    public static let version = "0.1.0"
    /// Where Library > Browse packs looks first. The website publishes this file (see scripts/build-site.mjs).
    public static let packIndexURL = "https://sonicflow.nathanfennel.com/packs/index.json"
}

extension JSONEncoder {
    public static var iso: JSONEncoder { let e = JSONEncoder(); e.dateEncodingStrategy = .iso8601; e.outputFormatting = [.sortedKeys]; return e }
}
extension JSONDecoder {
    public static var iso: JSONDecoder { let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601; return d }
}

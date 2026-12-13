import Foundation

/// A list of shared packs, published as one JSON file anywhere (a git repository, a website, a shared folder).
/// No accounts: SonicFlow reads the file, downloads the pack, checks its SHA-256 and then shows the usual pack review.
public struct PackIndex: Codable, Hashable, Sendable {
    public var schemaVersion: Int = 1
    public var name: String?
    /// ISO date the index was written.
    public var updated: String?
    public var packs: [Entry]

    public struct Entry: Codable, Hashable, Sendable, Identifiable {
        public var id: String
        public var name: String
        public var app: String?
        public var version: String
        public var author: String?
        public var description: String?
        /// The pack file, absolute or relative to the index.
        public var url: String
        public var sha256: String
        public var permissions: [String]
        public var commands: Int
        public var decks: Int
        public var homepage: String?
        /// The pack's tags, from its pack.json.
        public var tags: [String]?
        /// The pack's notes for this version, so Browse packs can say what an update brings.
        public var whatsNew: PackManifest.Change?

        public init(id: String, name: String, app: String? = nil, version: String, author: String? = nil, description: String? = nil,
                    url: String, sha256: String, permissions: [String] = [], commands: Int = 0, decks: Int = 0, homepage: String? = nil,
                    tags: [String]? = nil, whatsNew: PackManifest.Change? = nil) {
            self.id = id; self.name = name; self.app = app; self.version = version; self.author = author; self.description = description
            self.url = url; self.sha256 = sha256; self.permissions = permissions; self.commands = commands; self.decks = decks; self.homepage = homepage
            self.tags = tags; self.whatsNew = whatsNew
        }
    }

    public init(name: String? = nil, updated: String? = nil, packs: [Entry]) {
        self.name = name; self.updated = updated; self.packs = packs
    }

    public enum Status: Equatable, Sendable { case notInstalled, installed, update(from: String) }

    /// Where an entry stands against the packs already installed.
    public static func status(of entry: Entry, installed: [String: String]) -> Status {
        guard let have = installed[entry.id] else { return .notInstalled }
        return VersionRequirement.compare(entry.version, have) > 0 ? .update(from: have) : .installed
    }

    /// Every tag in the index with how many packs have it, most used first.
    public var tags: [(tag: String, count: Int)] {
        var counts: [String: Int] = [:]
        for e in packs { for t in Set((e.tags ?? []).map { $0.lowercased() }) { counts[t, default: 0] += 1 } }
        return counts.map { (tag: $0.key, count: $0.value) }.sorted { $0.count != $1.count ? $0.count > $1.count : $0.tag < $1.tag }
    }

    /// Entries matching a search, best first, optionally only those with a tag. An empty query lists every pack by name.
    public func search(_ query: String, tag: String? = nil) -> [Entry] {
        let pool = tag.map { t in packs.filter { ($0.tags ?? []).contains { $0.caseInsensitiveCompare(t) == .orderedSame } } } ?? packs
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return pool.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending } }
        return pool.compactMap { e -> (Entry, Int)? in
            // Names and IDs match loosely; tags by their start; longer text only by whole words, so "live" doesn't match "delivery".
            if let best = [e.name, e.id].compactMap({ FuzzyMatch.score(q, $0) }).max() { return (e, best + 1000) }
            if (e.tags ?? []).contains(where: { $0.lowercased().hasPrefix(q.lowercased()) }) { return (e, 500) }
            let words = [e.description, e.author, e.app].compactMap { $0 }.joined(separator: " ")
            return words.range(of: "\\b" + NSRegularExpression.escapedPattern(for: q), options: [.regularExpression, .caseInsensitive]) != nil ? (e, 0) : nil
        }
        .sorted { $0.1 > $1.1 }
        .map(\.0)
    }

    /// The pack file's address. Relative URLs resolve against the index's own address.
    public static func resolve(_ entry: Entry, indexURL: URL) -> URL? {
        URL(string: entry.url, relativeTo: indexURL)?.absoluteURL
    }

    /// Only HTTPS, files on this Mac, and plain HTTP to this Mac (for testing an index before publishing it).
    public static func isAllowed(_ url: URL) -> Bool {
        switch url.scheme?.lowercased() {
        case "https", "file": return true
        case "http": return ["localhost", "127.0.0.1", "::1"].contains(url.host ?? "")
        default: return false
        }
    }

    /// Problems that would stop the index from working, one line each.
    public func problems() -> [String] {
        var out: [String] = []
        var seen = Set<String>()
        for (i, e) in packs.enumerated() {
            let name = "Pack \(i + 1) (\(e.id.isEmpty ? "no ID" : e.id))"
            if e.id.range(of: #"^[A-Za-z0-9._-]+$"#, options: .regularExpression) == nil { out.append("\(name): the ID can only use letters, numbers, dots, dashes and underscores.") }
            if !seen.insert(e.id).inserted { out.append("\(name): another pack has the same ID.") }
            if e.sha256.range(of: "^[0-9a-f]{64}$", options: .regularExpression) == nil { out.append("\(name): sha256 must be 64 lowercase hex characters.") }
            if e.url.isEmpty { out.append("\(name): needs a url.") }
            out += PackIndex.tagProblems(e.tags).map { "\(name): \($0)" }
        }
        return out
    }

    /// Tags are up to 8 short lowercase words (letters, numbers, dashes), so they read as filters and not as a description.
    public static func tagProblems(_ tags: [String]?) -> [String] {
        guard let tags else { return [] }
        var out: [String] = []
        if tags.count > 8 { out.append("has \(tags.count) tags; use 8 at most.") }
        for t in tags where t.range(of: "^[a-z0-9][a-z0-9-]{0,23}$", options: .regularExpression) == nil {
            out.append("the tag \"\(t)\" should be one lowercase word or a few joined with dashes, 24 characters at most.")
        }
        if Set(tags).count < tags.count { out.append("lists a tag twice.") }
        return out
    }
}

import Foundation

/// Finds an item by name in a pop-up menu that nests, such as a DAW's plug-in menu, without knowing how it's
/// organised: flat, by category, by maker, or both. The menu is read lazily, one submenu at a time, through
/// `children`, so the Mac action only opens the submenus it has to.
public enum MenuSearch {
    public struct Item: Hashable, Sendable {
        public var title: String
        public var hasSubmenu: Bool
        public init(_ title: String, submenu: Bool = false) { self.title = title; self.hasSubmenu = submenu }
    }

    public enum Result: Equatable, Sendable {
        /// The titles to choose, as the menu spells them.
        case found([String])
        /// Nothing by that name. `nearest` holds close names that were seen, for "Did you mean".
        case notFound(nearest: [String])
    }

    /// Pro Tools' plug-in submenus, by width: mono tracks list mono plug-ins under "plug-in", stereo tracks list
    /// stereo ones under "multichannel plug-in" and mono ones under "multi-mono plug-in". Spelled "plugin" from
    /// 2024.10; matching folds the hyphen.
    public static func proToolsLevels(width: String?) -> [String] {
        width?.lowercased() == "mono" || width == nil
            ? ["plug-in", "multichannel plug-in", "multi-mono plug-in"]
            : ["multichannel plug-in", "multi-mono plug-in", "plug-in"]
    }

    static let widths = ["mono", "stereo", "mono/stereo", "multi-mono", "multichannel", "quad", "lcr", "5.0", "5.1", "7.0", "7.1", "7.1.2", "7.1.4"]

    /// "EQ3 7-Band (mono)" gives ("EQ3 7-Band", "mono"). A title with no width in brackets keeps its whole name.
    public static func splitWidth(_ title: String) -> (name: String, width: String?) {
        let t = title.trimmingCharacters(in: .whitespaces)
        guard t.hasSuffix(")"), let open = t.lastIndex(of: "(") else { return (t, nil) }
        let inside = t[t.index(after: open)..<t.index(before: t.endIndex)].lowercased().trimmingCharacters(in: .whitespaces)
        guard widths.contains(inside) else { return (t, nil) }
        return (String(t[..<open]).trimmingCharacters(in: .whitespaces), inside)
    }

    /// How well a title fits: 0 for the name with the width asked for, or in any width when none is asked (Pro Tools
    /// only lists the widths that suit the track), 1 for the name with no width, 2 for another width. Nil when the
    /// name differs.
    static func fit(_ title: String, name: String, width: String?) -> Int? {
        let (n, w) = splitWidth(title)
        let wanted = splitWidth(name)
        guard MenuMatch.key(n) == MenuMatch.key(wanted.name) else { return nil }
        let want = (width ?? wanted.width)?.lowercased()
        guard let want else { return 0 }
        if w == want { return 0 }
        if w == nil || w == "mono/stereo" { return 1 }
        return 2
    }

    /// Searches breadth first: items at a level are checked before any submenu is opened, so an item Pro Tools
    /// puts at the top (Default EQ, Default Dynamics) is found at once. Submenus whose titles are in `prefer`
    /// open first, in that order. A perfect fit stops the search; otherwise the best fit seen is chosen.
    /// `budget` caps how many submenus are opened, since a full read of a big plug-in menu takes seconds.
    public static func find(_ name: String, width: String? = nil, prefer: [String] = [], maxDepth: Int = 4, budget: Int = 80,
                            children: ([String]) async throws -> [Item]) async rethrows -> Result {
        let preferKeys = prefer.map(MenuMatch.key)
        func rank(_ item: Item) -> Int { preferKeys.firstIndex(of: MenuMatch.key(item.title)) ?? preferKeys.count }
        var best: (fit: Int, path: [String])?
        var seen: [String] = []
        var queue: [[String]] = [[]]
        var opened = 0
        while !queue.isEmpty, opened < budget {
            let path = queue.removeFirst()
            let items = try await children(path)
            opened += 1
            for item in items where !item.title.isEmpty {
                if !item.hasSubmenu {
                    seen.append(splitWidth(item.title).name)
                    if let f = fit(item.title, name: name, width: width), f < (best?.fit ?? .max) {
                        best = (f, path + [item.title])
                        if f == 0 { return .found(best!.path) }
                    }
                }
            }
            guard path.count + 1 < maxDepth else { continue }
            let subs = items.filter(\.hasSubmenu).enumerated().sorted { a, b in
                let ra = path.isEmpty ? rank(a.element) : 0, rb = path.isEmpty ? rank(b.element) : 0
                return ra != rb ? ra < rb : a.offset < b.offset
            }
            queue += subs.map { path + [$0.element.title] }
        }
        if let best { return .found(best.path) }
        let names = Array(Set(seen)).sorted()
        return .notFound(nearest: nearest(splitWidth(name).name, in: names))
    }

    /// A path walked title by title, as the menu spells it, or nil when a level doesn't have the next one. For a path
    /// that says which of several items with one name is meant, such as the multichannel plug-in, not the multi-mono one.
    public static func follow(_ path: [String], children: ([String]) async throws -> [Item]) async rethrows -> [String]? {
        var here: [String] = []
        for (i, name) in path.enumerated() {
            let items = try await children(here)
            guard let hit = MenuMatch.pick(name, in: items.map(\.title)), items[hit].hasSubmenu == (i < path.count - 1) else { return nil }
            here.append(items[hit].title)
        }
        return here.isEmpty ? nil : here
    }

    /// Up to three names close to `name`: its letters in order (FuzzyMatch), or sharing its first word, such as
    /// "EQ3 7-Band" for "EQ7".
    static func nearest(_ name: String, in names: [String]) -> [String] {
        let firstWord = MenuMatch.key(String(name.split(separator: " ").first ?? ""))
        let scored = names.compactMap { n -> (String, Int)? in
            if let s = FuzzyMatch.score(name, n) { return (n, s + 100) }
            let k = MenuMatch.key(n)
            if firstWord.count >= 3, k.hasPrefix(String(firstWord.prefix(3))) { return (n, 0) }
            return nil
        }
        return scored.sorted { $0.1 != $1.1 ? $0.1 > $1.1 : $0.0 < $1.0 }.prefix(3).map(\.0)
    }

    /// Exact paths worth trying before any reading, as SoundFlow scripts do for Pro Tools: the category or maker
    /// submenu under the level for the track's width, then the flat list.
    public static func proToolsCandidates(name: String, category: String?, maker: String?, trackWidth: String) -> [[String]] {
        let stereo = trackWidth.lowercased() == "stereo"
        let levels: [(String, String)] = stereo
            ? [("multichannel plug-in", "stereo"), ("multi-mono plug-in", "mono")]
            : [("plug-in", "mono")]
        var out: [[String]] = []
        for (level, w) in levels {
            let item = "\(splitWidth(name).name) (\(w))"
            for folder in [category, maker].compactMap({ $0 }).filter({ !$0.isEmpty }) { out.append([level, folder, item]) }
            out.append([level, item])
        }
        return out
    }
}

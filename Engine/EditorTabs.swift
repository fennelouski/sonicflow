import Foundation

/// The commands open as tabs in the library's editor, in tab order. Opening one that's already open keeps its place;
/// past `limit`, the oldest-opened tab that has no unsaved changes and isn't the one being opened closes.
public struct EditorTabs: Codable, Equatable, Sendable {
    public var ids: [String]
    /// IDs from oldest to newest opened, to choose which tab makes room.
    var opened: [String]
    public var limit: Int

    public init(ids: [String] = [], limit: Int = 8) {
        self.ids = ids; self.opened = ids; self.limit = max(1, limit)
    }

    /// Opens a tab, or marks an open one as just used. `keep` are tabs with unsaved changes, which never close here.
    public mutating func open(_ id: String, keep: Set<String> = []) {
        opened.removeAll { $0 == id }
        opened.append(id)
        if !ids.contains(id) { ids.append(id) }
        while ids.count > limit, let victim = opened.first(where: { $0 != id && !keep.contains($0) }) {
            close(victim)
        }
    }

    /// Closes a tab and returns the tab to show next when it was the one showing: the one to its right, else its left.
    @discardableResult
    public mutating func close(_ id: String) -> String? {
        guard let i = ids.firstIndex(of: id) else { return nil }
        ids.remove(at: i)
        opened.removeAll { $0 == id }
        if ids.isEmpty { return nil }
        return ids[min(i, ids.count - 1)]
    }

    /// Closes every tab but one.
    public mutating func closeOthers(than id: String) {
        ids = ids.filter { $0 == id }
        opened = opened.filter { $0 == id }
    }

    /// Drops tabs for commands that no longer exist, such as after a delete or a pack removal.
    public mutating func prune(existing: Set<String>) {
        ids = ids.filter(existing.contains)
        opened = opened.filter(existing.contains)
    }

    /// Moves a tab before another, for drag and drop.
    public mutating func move(_ id: String, before target: String?) {
        guard let from = ids.firstIndex(of: id) else { return }
        ids.remove(at: from)
        if let target, let to = ids.firstIndex(of: target) { ids.insert(id, at: to) } else { ids.append(id) }
    }
}

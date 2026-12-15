import Foundation

/// A table an app shows, read through Accessibility as column names and rows of cell text, for `ui.table`.
/// It reads the two layouts apps use: one table whose columns carry the titles, and a header table followed by a
/// table of rows, as Pro Tools' Memory Locations window has had since 2023.6. A row whose cells start
/// "Selected. ", as Pro Tools marks them, counts as selected, and the prefix is taken off.
public struct UITable: Codable, Equatable, Sendable {
    public struct Row: Codable, Equatable, Sendable {
        public var cells: [String]
        public var selected: Bool
        public init(cells: [String], selected: Bool = false) { self.cells = cells; self.selected = selected }
    }

    public var columns: [String]
    public var rows: [Row]

    public init(columns: [String], rows: [Row]) { self.columns = columns; self.rows = rows }

    /// The tables found for a target, in window order. With more than one, the first is taken as the header and
    /// the last as the rows when the first has no rows of its own beyond a header row.
    public static func read(_ tables: [UIDumpNode]) -> UITable {
        guard let last = tables.last else { return UITable(columns: [], rows: []) }
        let data = rows(of: last)
        var columns: [String] = []
        if tables.count > 1, let header = tables.first { columns = headerTitles(header) }
        if columns.isEmpty { columns = columnTitles(last) }
        var out = data.map { row -> Row in
            var selected = false
            let cells = row.map { text -> String in
                let (t, s) = stripSelected(text)
                if s { selected = true }
                return t
            }
            return Row(cells: cells, selected: selected)
        }
        // A header row inside the data table, as when only one table was given: drop it if it matches the columns.
        if let first = out.first, !columns.isEmpty, first.cells == columns { out.removeFirst() }
        let width = max(columns.count, out.map(\.cells.count).max() ?? 0)
        while columns.count < width { columns.append("Column \(columns.count + 1)") }
        return UITable(columns: columns, rows: out)
    }

    /// The column for a name: an exact match first, then one that starts with it, ignoring case.
    public func column(_ name: String) -> Int? {
        let n = name.lowercased()
        return columns.firstIndex { $0.lowercased() == n } ?? columns.firstIndex { $0.lowercased().hasPrefix(n) }
    }

    /// As JSON for scripts: `{ columns, rows: [{ cells, selected, values: { column: text } }] }`. A column name used
    /// twice keeps its first non-empty value in `values`.
    public var json: JSONValue {
        .object([
            "columns": .array(columns.map { .string($0) }),
            "rows": .array(rows.map { r in
                var values: [String: JSONValue] = [:]
                for (i, c) in columns.enumerated() where i < r.cells.count {
                    if case .string(let had)? = values[c], !had.isEmpty { continue }
                    values[c] = .string(r.cells[i])
                }
                return .object(["cells": .array(r.cells.map { .string($0) }), "selected": .bool(r.selected), "values": .object(values)])
            }),
        ])
    }

    // MARK: Reading the tree

    static func isRole(_ n: UIDumpNode, _ role: String) -> Bool { n.role == role || n.role == "AX" + role }

    /// A cell's text: its first static text's title or value, else its own.
    static func text(_ cell: UIDumpNode) -> String {
        func first(_ n: UIDumpNode) -> UIDumpNode? {
            if isRole(n, "StaticText") || isRole(n, "TextField") { return n }
            for c in n.children ?? [] { if let f = first(c) { return f } }
            return nil
        }
        let n = first(cell) ?? cell
        for s in [n.title, n.value, n.label, cell.title, cell.value] { if let s, !s.isEmpty { return s.trimmingCharacters(in: .whitespaces) } }
        return ""
    }

    /// A row's cells: its children with the cell role, or, without any, all its children.
    static func cells(_ row: UIDumpNode) -> [String] {
        let kids = row.children ?? []
        let cells = kids.filter { isRole($0, "Cell") }
        return (cells.isEmpty ? kids : cells).map(text)
    }

    /// Every row in a table, depth first, not looking inside a row.
    static func rowNodes(_ n: UIDumpNode) -> [UIDumpNode] {
        var out: [UIDumpNode] = []
        for c in n.children ?? [] { if isRole(c, "Row") { out.append(c) } else { out += rowNodes(c) } }
        return out
    }

    static func rows(of table: UIDumpNode) -> [[String]] { rowNodes(table).map(cells) }

    /// The header table's titles: its first row's cells (also when the row sits under a column, as in Pro Tools
    /// 2023.12), or else its columns' titles.
    static func headerTitles(_ header: UIDumpNode) -> [String] {
        for row in rowNodes(header) { let t = cells(row); if t.contains(where: { !$0.isEmpty }) { return t } }
        return columnTitles(header)
    }

    static func columnTitles(_ table: UIDumpNode) -> [String] {
        let cols = (table.children ?? []).filter { isRole($0, "Column") }
        let titles = cols.map { ($0.title ?? $0.label ?? "").trimmingCharacters(in: .whitespaces) }
        return titles.contains(where: { !$0.isEmpty }) ? titles : []
    }

    static func stripSelected(_ s: String) -> (String, Bool) {
        var t = s, found = false
        while t.hasPrefix("Selected. ") { t.removeFirst("Selected. ".count); found = true }
        return (t, found)
    }
}

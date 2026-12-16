import Foundation

/// Compares a saved version of a command with the current one, line by line, for History's preview before Restore.
/// A script compares its source; a macro compares one line per step, as the step list describes it.
public enum VersionDiff {
    public enum Kind: String, Sendable, Equatable { case same, added, removed }

    public struct Line: Equatable, Sendable {
        public var kind: Kind
        public var text: String
        public init(_ kind: Kind, _ text: String) { self.kind = kind; self.text = text }
    }

    /// The lines a command is compared by.
    public static func lines(_ command: Command) -> [String] {
        if case .script(let source) = command.kind {
            return source.trimmingCharacters(in: .newlines).components(separatedBy: "\n")
        }
        var out: [String] = []
        func walk(_ steps: [Step], depth: Int) {
            for s in steps {
                out.append(String(repeating: "  ", count: depth) + (s.disabled ? "(off) " : "") + StepDescriber.describe(s))
                for key in Step.nestedKeys {
                    if let inner = s.json[key]?.arrayValue { walk(inner.map { Step(json: $0) }, depth: depth + 1) }
                }
            }
        }
        walk(command.steps, depth: 0)
        return out
    }

    /// What changes going from `old` to `new`: lines only in `old` are removed, lines only in `new` are added.
    /// A longest-common-subsequence diff; commands are short enough for its quadratic table.
    public static func diff(old: [String], new: [String]) -> [Line] {
        let n = old.count, m = new.count
        guard n * m <= 4_000_000 else {
            return old.map { Line(.removed, $0) } + new.map { Line(.added, $0) }
        }
        var table = Array(repeating: Array(repeating: 0, count: m + 1), count: n + 1)
        for i in stride(from: n - 1, through: 0, by: -1) {
            for j in stride(from: m - 1, through: 0, by: -1) {
                table[i][j] = old[i] == new[j] ? table[i + 1][j + 1] + 1 : max(table[i + 1][j], table[i][j + 1])
            }
        }
        var out: [Line] = []
        var i = 0, j = 0
        while i < n || j < m {
            if i < n, j < m, old[i] == new[j] { out.append(Line(.same, old[i])); i += 1; j += 1 }
            else if j < m, i == n || table[i][j + 1] >= table[i + 1][j] { out.append(Line(.added, new[j])); j += 1 }
            else { out.append(Line(.removed, old[i])); i += 1 }
        }
        return out
    }

    /// "3 lines added, 1 removed", or "Same as now".
    public static func summary(_ lines: [Line]) -> String {
        let added = lines.filter { $0.kind == .added }.count, removed = lines.filter { $0.kind == .removed }.count
        if added == 0 && removed == 0 { return "Same as now" }
        var parts: [String] = []
        if added > 0 { parts.append("\(added) line\(added == 1 ? "" : "s") added") }
        if removed > 0 { parts.append("\(removed) removed") }
        return parts.joined(separator: ", ") + " since this version"
    }
}

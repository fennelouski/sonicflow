import Foundation

/// Loose matching for menu item titles, used after an exact match fails.
/// Apps respell items between versions, such as Pro Tools' "plug-in" becoming "plugin" in 2024.10,
/// so a menu path written for one version still finds the item in the other.
public enum MenuMatch {
    /// Case, "…" and "...", hyphens and spaces folded: "Multichannel Plug-In" and "multichannel plugin" give the same key.
    public static func key(_ s: String) -> String {
        s.replacingOccurrences(of: "…", with: "...")
            .lowercased()
            .unicodeScalars.filter { !CharacterSet.whitespacesAndNewlines.contains($0) && $0 != "-" && $0 != "\u{2010}" && $0 != "\u{2011}" }
            .map(String.init).joined()
    }

    public static func loosely(_ pattern: String, _ title: String) -> Bool {
        let p = key(pattern)
        return !p.isEmpty && p == key(title)
    }

    /// The index of the item to choose: an exact title (case and "…" aside) first, else a loose one.
    /// A wildcard pattern is left to the caller's own matching.
    public static func pick(_ pattern: String, in titles: [String?]) -> Int? {
        let norm = { (s: String) in s.replacingOccurrences(of: "…", with: "...").trimmingCharacters(in: .whitespacesAndNewlines) }
        let p = norm(pattern)
        if let i = titles.firstIndex(where: { $0.map { norm($0).caseInsensitiveCompare(p) == .orderedSame } ?? false }) { return i }
        if p.contains("*") || p.contains("?") { return nil }
        return titles.firstIndex { $0.map { loosely(p, $0) } ?? false }
    }
}

import Foundation

/// Apps whose bundle ID changes with each major version, such as iZotope RX (com.izotope.RX10, RX11, RX12).
/// A command, deck or trigger names the family's ID, and it works with whichever version is installed:
/// the frontmost app is reported by its family ID, and actions look for each member in turn, newest first.
public enum AppFamily {
    public static let families: [String: [String]] = [
        "com.izotope.RX": ["com.izotope.RX12", "com.izotope.RX11", "com.izotope.RX10"],
    ]

    /// The bundle IDs to look for, newest first: the family's members, or the ID alone.
    public static func members(_ id: String) -> [String] {
        if let m = families[id] { return m }
        return [id]
    }

    /// The ID a command uses: the family's for a member, otherwise the ID itself.
    public static func canonical(_ id: String) -> String {
        families.first { $0.value.contains(id) }?.key ?? id
    }
    /// The same for an ID that may be missing, such as the frontmost app's.
    public static func canonical(optional id: String?) -> String? { id.map { canonical($0) } }

    /// True when both name the same app, counting every version of a family as one.
    public static func same(_ a: String?, _ b: String?) -> Bool {
        guard let a, let b else { return a == b }
        return canonical(a) == canonical(b)
    }
}

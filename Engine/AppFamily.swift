import Foundation

/// Apps whose bundle ID changes with each major version, such as iZotope RX (com.izotope.RX8 to RX12) and Cubase.
/// A command, deck or trigger names the family's ID, and it works with whichever version is installed:
/// the frontmost app is reported by its family ID, and actions look for each member in turn, newest first.
public enum AppFamily {
    public static let families: [String: [String]] = [:]

    /// Apps whose bundle ID is a fixed start and the version number, such as Steinberg's com.steinberg.cubase14 and
    /// com.steinberg.nuendo15 (also with "pro" or nothing after it), and iZotope's com.izotope.RX11. Any number
    /// matches, so an older RX 8 works, and a new version works on its first day without an update.
    public static let versioned: [String] = ["com.steinberg.cubase", "com.steinberg.nuendo", "com.izotope.RX"]
    /// The numbers to look for when finding an installed copy, newest first.
    static let versionRange = Array((8...30).reversed())

    /// The bundle IDs to look for, newest first: the family's members, or the ID alone.
    public static func members(_ id: String) -> [String] {
        if let m = families[id] { return m }
        if versioned.contains(id) { return versionRange.map { id + String($0) } + [id + "pro", id] }
        return [id]
    }

    /// The ID a command uses: the family's for a member, otherwise the ID itself.
    public static func canonical(_ id: String) -> String {
        if let f = families.first(where: { $0.value.contains(id) })?.key { return f }
        let lower = id.lowercased()
        for prefix in versioned where lower.hasPrefix(prefix.lowercased()) {
            let rest = lower.dropFirst(prefix.count)
            if rest.isEmpty || rest == "pro" || rest.allSatisfy(\.isNumber) { return prefix }
        }
        return id
    }

    /// The version number in a member's bundle ID, such as 14 for com.steinberg.cubase14.
    public static func versionNumber(_ id: String) -> Int? {
        let lower = id.lowercased()
        guard let prefix = versioned.first(where: { lower.hasPrefix($0.lowercased()) }) else { return nil }
        return Int(lower.dropFirst(prefix.count))
    }
    /// The same for an ID that may be missing, such as the frontmost app's.
    public static func canonical(optional id: String?) -> String? { id.map { canonical($0) } }

    /// True when both name the same app, counting every version of a family as one.
    public static func same(_ a: String?, _ b: String?) -> Bool {
        guard let a, let b else { return a == b }
        return canonical(a) == canonical(b)
    }
}

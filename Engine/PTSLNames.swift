import Foundation

/// Names as SoundFlow scripts write them (selectTracksByName, trackNames) and as Avid's scripting SDK takes them
/// (SelectTracksByName, track_names). The SDK's JSON uses snake_case keys.
public enum PTSLNames {
    /// selectTracksByName or select_tracks_by_name to SelectTracksByName. A name already in that form is kept.
    public static func command(_ name: String) -> String {
        var s = name.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("CId_") { s.removeFirst(4) }
        if s.contains("_") { return s.split(separator: "_").map { $0.prefix(1).uppercased() + $0.dropFirst() }.joined() }
        return s.prefix(1).uppercased() + s.dropFirst()
    }

    /// trackNames to track_names. Keys that are already snake_case stay as they are.
    public static func snake(_ key: String) -> String {
        var out = ""
        let chars = Array(key)
        for (i, c) in chars.enumerated() {
            if c.isUppercase {
                let prevLower = i > 0 && (chars[i - 1].isLowercase || chars[i - 1].isNumber)
                // A plural acronym, such as IDs, stays one word.
                let pluralEnd = i + 2 == chars.count && chars[i + 1] == "s"
                let nextLower = i + 1 < chars.count && chars[i + 1].isLowercase && !pluralEnd
                if i > 0 && (prevLower || (nextLower && chars[i - 1].isUppercase)) { out.append("_") }
                out.append(Character(c.lowercased()))
            } else {
                out.append(c)
            }
        }
        return out
    }

    /// track_names to trackNames, for answers handed back to scripts written for SoundFlow.
    public static func camel(_ key: String) -> String {
        let parts = key.split(separator: "_", omittingEmptySubsequences: true)
        guard let first = parts.first else { return key }
        return String(first) + parts.dropFirst().map { $0.prefix(1).uppercased() + $0.dropFirst() }.joined()
    }

    /// Rewrites every object key in a JSON value.
    public static func keys(_ v: JSONValue, _ f: (String) -> String) -> JSONValue {
        switch v {
        case .object(let o): return .object(Dictionary(o.map { (f($0.key), keys($0.value, f)) }, uniquingKeysWith: { a, _ in a }))
        case .array(let a): return .array(a.map { keys($0, f) })
        default: return v
        }
    }
}

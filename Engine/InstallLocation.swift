import Foundation

/// Where the app runs from. Opened straight from Downloads, macOS runs it from a randomized read-only copy
/// (App Translocation), and permissions granted to that copy don't follow the app when it's moved later.
public enum InstallLocation {
    public enum Problem: Equatable, Sendable {
        /// Running from macOS's temporary copy of an app that hasn't been moved yet.
        case translocated
        /// Running from somewhere other than an Applications folder, such as Downloads or a disk image.
        case outsideApplications(folder: String)
    }

    /// Nil when the app is in /Applications or ~/Applications (or a folder inside either).
    public static func problem(bundlePath: String, home: String = NSHomeDirectory()) -> Problem? {
        let path = (bundlePath as NSString).standardizingPath
        if path.contains("/AppTranslocation/") { return .translocated }
        let homeApps = (home as NSString).appendingPathComponent("Applications") + "/"
        if path.hasPrefix("/Applications/") || path.hasPrefix(homeApps) { return nil }
        var folder = (path as NSString).deletingLastPathComponent
        if folder.hasPrefix(home + "/") { folder = "~" + folder.dropFirst(home.count) }
        return .outsideApplications(folder: folder)
    }

    /// One sentence for setup, or nil when nothing needs doing.
    public static func advice(_ problem: Problem?, appName: String) -> String? {
        switch problem {
        case nil: return nil
        case .translocated:
            return "macOS is running \(appName) from a temporary copy because it hasn't been moved yet. Quit, drag \(appName) into Applications, and open it from there before you give it permissions, so they stick."
        case .outsideApplications(let folder):
            return "\(appName) is running from \(folder). Quit, drag it into Applications, and open it from there before you give it permissions, so they stick."
        }
    }
}
